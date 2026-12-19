import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:messenger/api.dart';
import 'package:messenger/keys.dart';
import 'package:messenger/live.dart';
import 'package:messenger/settings.dart';
import 'package:messenger/store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'live_test.dart' show FakeServer, settle, start;
import 'store_test.dart' show until;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('код: опечатка видна сразу, регистр, пробелы и русские буквы не мешают', () {
    final codes = {for (var i = 0; i < 50; i++) RecoveryCode.make()};
    expect(codes, hasLength(50));
    for (final c in codes) {
      expect(c, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{28}$')));
      expect(RecoveryCode.read(' ${RecoveryCode.groups(c).join(' - ').toLowerCase()}\n'), c);
      final lookalike = {'A': 'А', 'B': 'В', 'C': 'С', 'E': 'Е', 'H': 'Н', 'K': 'К', 'M': 'М', 'P': 'Р', 'T': 'Т', 'X': 'Х', '0': 'О', '1': 'l'};
      expect(RecoveryCode.read(c.split('').map((x) => lookalike[x] ?? x).join()), c);
      expect(RecoveryCode.read(c.substring(1)), isNull);
    }
    final c = codes.first;
    var caught = 0;
    for (var i = 0; i < 28; i++) {
      if (RecoveryCode.read(c.replaceRange(i, i + 1, c[i] == '7' ? '8' : '7')) == null) caught++;
    }
    expect(caught, greaterThan(26)); // 12 проверочных бит пропускают одну опечатку из 4096
  });

  test('первое устройство создаёт ключи, второе открывает их кодом, чужое не проходит', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({});
    Store.home = Directory.systemTemp.createTempSync('galinka-keys');
    final server = FakeServer()..keys = {'master': null, 'backup': null, 'devices': <dynamic>[]};
    Api.server = 'http://galinka.test';
    Api.client = server.client;
    addTearDown(() {
      Api.server = '';
      Api.token = null;
      Live.i = null;
      try {
        Store.home!.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows не отдаёт открытый файл; папка временная.
      }
      Store.home = null;
    });
    final there = server.keys!, devices = there['devices'] as List;

    await Live.signIn('kirill', 'верный-пароль');
    await until(() => Live.i!.keys.state == KeyState.ready);
    final keys = Live.i!.keys, code = keys.code!;
    expect(keys.saved, isFalse);
    expect(jsonEncode(there), isNot(contains(code)));
    final d = devices.single as Map;
    Future<bool> signed(Map d) => Ed25519().verify(
          utf8.encode('galinka-device-v1\nu1\n${d['id']}\n${d['key']}'),
          signature: Signature(base64Decode(d['signature'] as String), publicKey: SimplePublicKey(base64Decode(there['master'] as String), type: KeyPairType.ed25519)),
        );
    expect(await signed(d), isTrue);
    await keys.markSaved();

    // Перезапуск: те же ключи, второй раз ничего не создаётся.
    expect(await Live.restore(), isTrue);
    await until(() => Live.i!.keys.state == KeyState.ready);
    expect((Live.i!.keys.code, Live.i!.keys.saved, devices.length), (code, true, 1));

    // Выход стирает ключи с устройства.
    await Live.signOut();
    expect(await const FlutterSecureStorage().readAll(), isEmpty);

    // Новое устройство.
    server.token = 'другой';
    await Live.signIn('kirill', 'верный-пароль');
    await until(() => Live.i!.keys.state == KeyState.locked);
    final fresh = Live.i!.keys;
    expect(fresh.code, isNull);
    expect(await fresh.unlock('опечатка'), isFalse);
    expect(await fresh.unlock(RecoveryCode.make()), isFalse);
    expect(devices, hasLength(1));
    expect(await fresh.unlock(code.toLowerCase()), isTrue);
    expect((fresh.state, fresh.code, fresh.saved, devices.length), (KeyState.ready, code, true, 2));
    expect(await signed(devices.last as Map), isTrue);
    expect((devices.last as Map)['key'], isNot(d['key']));

    // Сервер подменил главный ключ: код подошёл к копии, но ключи от разного.
    await Live.signOut();
    server.token = 'третий';
    there['master'] = base64Encode(List.filled(32, 7));
    await Live.signIn('kirill', 'верный-пароль');
    await until(() => Live.i!.keys.state == KeyState.locked);
    expect(await Live.i!.keys.unlock(code), isFalse);
    await Live.signOut();
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('файл базы зашифрован, без ключа она не открывается', () async {
    FlutterSecureStorage.setMockInitialValues({});
    Store.home = Directory.systemTemp.createTempSync('galinka-crypt');
    addTearDown(() {
      Store.home!.deleteSync(recursive: true);
      Store.home = null;
    });
    final s = (await Store.open())!..put('приметный-чат', FakeServer.msg('m1', 'u2', 'Тайное сообщение', 1));
    s.hold('n1', 'приметный-чат', {'text': 'Тайный черновик'});
    s.close();
    final raw = [for (final f in Directory('${Store.home!.path}/store').listSync().whereType<File>()) utf8.decode(f.readAsBytesSync(), allowMalformed: true)].join();
    expect(raw, isNotEmpty);
    for (final open in ['Тайн', 'SQLite format', 'messages', 'приметный-чат']) {
      expect(raw, isNot(contains(open)));
    }
    final again = (await Store.open())!;
    expect(again.messages('приметный-чат').single['body'], 'Тайное сообщение');
    again.close();
    await Store.forgetKey();
    final other = (await Store.open())!;
    expect(other.messages('приметный-чат'), isEmpty);
    other.close();
  });

  testWidgets('экран кода: показать, отметить сохранённым, ввести на новом устройстве', (t) async {
    final there = <String, dynamic>{'master': null, 'backup': null, 'devices': <dynamic>[]};
    late Keys keys;
    Future<dynamic> ask(String method, String path, {Object? body}) async {
      if (method == 'GET') return there;
      final b = body! as Map<String, dynamic>;
      if (path == '/me/keys') there.addAll({'master': b['master'], 'backup': b['backup']});
      return {'ok': true};
    }

    FlutterSecureStorage.setMockInitialValues({});
    keys = Keys('u1', ask);
    await t.runAsync(keys.sync);
    final code = keys.code!;
    await start(t, RecoveryPage(keys));
    for (final g in RecoveryCode.groups(code)) {
      expect(find.text(g), findsWidgets);
    }
    await t.tap(find.text('Код сохранён'));
    await settle(t, 5);
    expect(keys.saved, isTrue);
    expect(find.text('Код сохранён'), findsNothing);

    FlutterSecureStorage.setMockInitialValues({});
    final fresh = Keys('u1', ask);
    await t.runAsync(fresh.sync);
    expect(fresh.state, KeyState.locked);
    await start(t, RecoveryPage(fresh));
    await t.enterText(find.byType(TextField), '123');
    await t.tap(find.text('Продолжить'));
    await settle(t, 3);
    expect(find.textContaining('опечатка'), findsOneWidget);
    await t.enterText(find.byType(TextField), code);
    await t.tap(find.text('Продолжить'));
    for (var i = 0; i < 50 && fresh.state != KeyState.ready; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(fresh.code, code);
    await settle(t, 60);
  });
}
