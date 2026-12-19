import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:messenger/api.dart';
import 'package:messenger/conversation.dart';
import 'package:messenger/live.dart';
import 'package:messenger/media.dart';
import 'package:messenger/store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'live_test.dart' show FakeServer;

Map<String, dynamic> msg(int n, [String? body]) => FakeServer.msg('m${'$n'.padLeft(4, '0')}', 'u2', body ?? 'Сообщение $n', n);

Future<void> until(bool Function() ok) async {
  for (var i = 0; i < 100 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  expect(ok(), isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    Store.home = Directory.systemTemp.createTempSync('galinka-store');
  });
  tearDown(() {
    Store.home!.deleteSync(recursive: true);
    Store.home = null;
  });

  test('история в базе сплошная: страница смыкается, удаляет пропавшее и забывает прошлое за дырой', () async {
    final s = (await Store.open())!;
    List<int> ids(List<Map<String, dynamic>> rows) => [for (final m in rows) int.parse((m['id'] as String).substring(1))];
    s.page('c1', [for (var n = 10; n < 20; n++) msg(n)], more: true);
    s.page('c1', [for (var n = 1; n < 10; n++) msg(n)], more: false, before: 'm0010');
    expect(ids(s.messages('c1')), [for (var n = 1; n < 20; n++) n]);
    expect(ids(s.messages('c1', before: 'm0010', limit: 3)), [7, 8, 9]);
    expect(ids(s.messages('c1', through: 'm0018')), [18, 19]);

    s.page('c1', [for (var n = 12; n < 22; n++) if (n != 15) msg(n)], more: true); // 15 удалили
    expect(ids(s.messages('c1')), [for (var n = 1; n < 22; n++) if (n != 15) n]);

    expect(ids(s.search('сообщение 2')), [21, 20, 2]);
    s.readTo('c1', 'm0003');
    expect([for (final m in s.messages('c1')) if (m['read_by'] == 1) m['id']], ['m0001', 'm0002', 'm0003']);

    s.page('c1', [for (var n = 40; n < 50; n++) msg(n)], more: true); // между 21 и 40 — дыра
    expect(ids(s.messages('c1')), [for (var n = 40; n < 50; n++) n]);
    s.put('c1', msg(51)..['expires_at'] = '2026-01-02T00:00:00.000Z'); // срок вышел
    expect(ids(s.messages('c1')).last, 49);

    // Альбом создан в одну миллисекунду: порядок — как у сервера, даже если страница разрезала его пополам.
    final album = [for (final id in ['d', 'b', 'c', 'a']) FakeServer.msg(id, 'u2', '', 55)];
    s.page('c3', album.sublist(2), more: true);
    s.page('c3', album.sublist(0, 2), more: false, before: 'c');
    s.put('c3', album[1]);
    expect([for (final m in s.messages('c3')) m['id']], ['d', 'b', 'c', 'a']);
    expect([for (final m in s.messages('c3', before: 'c')) m['id']], ['d', 'b']);
    s.saveChats([{'id': 'c2'}]);
    expect(s.messages('c1'), isEmpty);
    s.close();
  });

  test('испорченный файл базы не мешает запуску', () async {
    File('${Store.home!.path}/store/galinka.db')
      ..createSync(recursive: true)
      ..writeAsStringSync('это не база' * 1000);
    final s = await Store.open();
    expect(s, isNotNull);
    s!.close();
  });

  test('перезапуск без сети: чаты и переписка на месте, неотправленное уходит потом, выход всё стирает', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final server = FakeServer();
    Api.server = 'http://galinka.test';
    Api.client = server.client;
    addTearDown(() {
      Api.server = '';
      Api.token = null;
      Live.i = null;
    });
    await Live.signIn('kirill', 'верный-пароль');
    await until(() => Live.i!.saved('c1').length == 1); // чат не открывали, а он уже в базе
    server.messages.add(msg(5, 'Из события'));
    server.push({'type': 'message', 'chatId': 'c1', 'message': server.messages.last});
    await until(() => Live.i!.saved('c1').length == 2);

    server.online = false;
    server.events.addError(http.ClientException('обрыв'));
    await until(() => Live.i!.offline);
    Live.i!.send('c1', 'Из метро', reply: const Msg('Из события', '', id: 'm0005', author: 'Маша'));
    final bytes = Uint8List.fromList(List.generate(600 * 1024, (i) => i % 251));
    final file = Outgoing('a.bin', 'application/octet-stream', bytes, asFile: true);
    Live.i!.post('c1', const Msg('Файл', ''), [file]);
    await until(() => file.kept);

    expect(await Live.restore(), isTrue);
    final live = Live.i!;
    expect(live.chats.single.name, 'Маша');
    expect(live.chats.single.online, isFalse);
    expect([for (final m in live.saved('c1')) m.text], ['Привет с сервера', 'Из события']);
    expect((await live.history('c1')).msgs, hasLength(2));
    expect((await live.search('событ')).single.$2.text, 'Из события');
    expect([for (final m in live.outbox['c1']!) (m.text, m.reply?.text, m.file?.name)], [('Из метро', 'Из события', null), ('Файл', null, 'a.bin')]);
    expect(live.unsent, isTrue);

    server.online = true;
    await until(() => server.sent.length == 2 && !live.unsent);
    expect({for (final m in server.sent) m['body']}, {'Из метро', 'Файл'});
    expect(server.uploads.values.single, bytes);
    final outbox = Directory('${Store.home!.path}/store/outbox');
    await until(() => outbox.listSync().isEmpty);

    await Live.signOut();
    expect(Directory('${Store.home!.path}/store').existsSync(), isFalse);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
