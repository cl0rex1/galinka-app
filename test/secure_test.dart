import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/api.dart';
import 'package:messenger/keys.dart';
import 'package:messenger/secure.dart';
import 'package:messenger/store.dart';

/// Поддельный сервер зашифрованных чатов с теми же правилами, что и настоящий (tests/secure-chats.test.ts).
class Relay {
  final members = <String>{};
  final identities = <String, String>{}; // человек → открытый главный ключ
  final devices = <String, String>{}; // устройство → человек
  final packages = <String, List<String>>{}, last = <String, String>{};
  final log = <Json>[], rows = <String, Json>{}, welcomes = <String, Json>{};
  final archive = <String, Json>{}; // «человек/сообщение» → {n, data}
  Json? group;

  /// Перед следующим изменением состава случится это: так устраивается гонка.
  Future<void> Function()? race;

  /// Ответ на следующий такой запрос потеряется после того, как сервер всё принял.
  String? lost;

  List<String> get wanted => [for (final d in devices.entries) if (members.contains(d.value) && last.containsKey(d.key)) d.key];

  void check(Json b) {
    final inside = {...group!['devices'] as List};
    if (group!['epoch'] != b['epoch'] || inside.length != wanted.length || !wanted.every(inside.contains)) throw const ApiError(409, 'состав');
  }

  int add(Json e) {
    log.add({'n': log.length + 1, ...e});
    return log.length;
  }

  Future<dynamic> call(String user, String device, String method, String path, Map<String, String>? query, Object? body) async {
    final r = await _answer(user, device, '$method $path', query, body as Json? ?? const {});
    if ('$method $path' == lost) {
      lost = null;
      throw const ApiError(0, 'ответ потерялся');
    }
    return jsonDecode(jsonEncode(r));
  }

  Future<Object?> _answer(String user, String device, String what, Map<String, String>? query, Json b) async {
    switch (what) {
      case 'GET /me/keys':
        return {'devices': [{'id': device, 'packages': packages[device]?.length ?? 0, 'ready': last.containsKey(device)}]};
      case 'POST /me/packages':
        if (b['lastResort'] case final String l) {
          last[device] = l;
          packages[device] = [];
        }
        packages[device]!.addAll((b['packages'] as List).cast());
        return {};
      case 'POST /me/archive':
        for (final i in (b['items'] as List).cast<Json>()) {
          if ((archive['$user/${i['id']}']?['n'] as int? ?? -1) <= (i['n'] as int)) archive['$user/${i['id']}'] = {'n': i['n'], 'data': i['data']};
        }
        return {};
      case 'POST /chats/c/secure':
        if (group != null) throw const ApiError(409, 'уже');
        return group = {'epoch': 0, 'info': b['info'], 'devices': [device]};
      case 'GET /chats/c/secure':
        if (group == null) return {'encrypted': false};
        final after = int.parse(query!['after']!), w = welcomes[device];
        return {
          'encrypted': true, 'epoch': group!['epoch'], 'inside': (group!['devices'] as List).contains(device),
          'devices': [for (final d in wanted) {'id': d, 'user': devices[d]}], 'masters': identities,
          'welcome': w != null && (w['n'] as int) > after ? w : null, 'more': false,
          'entries': [for (final e in log) if ((e['n'] as int) > after) {...e, 'sealed': archive['$user/${e['message']}']}],
        };
      case 'GET /chats/c/secure/info':
        return {'epoch': group!['epoch'], 'info': group!['info']};
      case 'POST /chats/c/secure/packages':
        return {'packages': [
          for (final d in (b['devices'] as List).cast<String>()) {'device': d, 'data': packages[d]!.isEmpty ? last[d] : packages[d]!.removeAt(0)},
        ]};
      case 'POST /chats/c/secure/commits':
        final first = race;
        race = null;
        await first?.call();
        if (group!['epoch'] != b['epoch']) throw const ApiError(409, 'опоздали');
        final n = add({'epoch': b['epoch'], 'device': device, 'message': null, 'data': b['data']});
        group = {'epoch': (b['epoch'] as int) + 1, 'info': b['info'], 'devices': b['devices']};
        for (final d in b['added'] as List? ?? []) {
          welcomes[d as String] = {'n': n, 'data': b['welcome']};
        }
        return {'n': n};
      case 'POST /chats/c/messages':
        final all = [...?(b['before'] as List?)?.cast<Json>(), b];
        if (rows.containsKey(b['nonce'])) return {'id': b['nonce']};
        for (final m in all) {
          check(m['secure'] as Json);
        }
        for (final m in all) {
          final id = m['nonce'] as String, s = m['secure'] as Json;
          rows[id] = {
            'id': id, 'chat_id': 'c', 'secure': true, 'sender_id': user, 'body': 'Сообщение зашифровано.', 'created_at': '2026-01-01T00:00:00Z',
            if (m['fileId'] != null) 'file': {'id': m['fileId'], 'name': 'Зашифрованный файл', 'size': 1, 'as_file': true},
          };
          archive['$user/$id'] = {'n': add({'epoch': s['epoch'], 'device': device, 'message': id, 'data': s['data']}), 'data': s['archive']};
        }
        return {'id': b['nonce']};
      case 'POST /chats/c/secure/events':
        check(b);
        final n = add({'epoch': b['epoch'], 'device': device, 'message': b['on'], 'data': b['data']});
        archive['$user/${b['on']}'] = {'n': n, 'data': b['archive']};
        return {'n': n};
    }
    throw StateError(what);
  }
}

/// Устройство человека: свои ключи, своя база и своя группа.
class Phone {
  Phone(this.relay, this.user, this.keys, this.dir);

  final Relay relay;
  final String user;
  final DeviceKeys keys;
  final Directory dir;
  late Store store;
  late Secure secure;

  static final _ed = Ed25519();
  static final master = <String, SimpleKeyPair>{};
  static var _n = 0;

  static Future<Phone> make(Relay relay, String user, Directory home, {bool forged = false}) async {
    final m = master[user] ??= await _ed.newKeyPair(), seed = SecretKeyData.random(length: 32).bytes;
    final public = (await (await _ed.newKeyPairFromSeed(seed)).extractPublicKey()).bytes, id = 'd${++_n}';
    final by = forged ? await _ed.newKeyPair() : m;
    final signature = await _ed.sign(utf8.encode(['galinka-device-v1', user, id, base64Encode(public)].join('\n')), keyPair: by);
    final p = Phone(relay, user, (
      id: id, seed: seed, public: public, signature: signature.bytes, master: (await m.extractPublicKey()).bytes,
      archive: List.filled(32, user.codeUnitAt(0)), groups: SecretKeyData.random(length: 32).bytes,
    ), Directory('${home.path}/$id')..createSync());
    relay.identities[user] = base64Encode(p.keys.master);
    relay.devices[id] = user;
    await p.open(fresh: true);
    return p;
  }

  Future<void> open({bool fresh = false}) async {
    Store.home = dir;
    store = (await Store.open(fresh: fresh))!;
    secure = await Secure.open(me: user, keys: keys, store: store,
        ask: (method, path, {query, body}) => relay.call(user, keys.id, method, path, query, body));
  }

  Future<void> close() async {
    await secure.close();
    store.close();
  }

  /// Что видно в сообщении после чтения ряда; null — не открылось.
  Future<Json?> see(String id, {bool sync = true}) async {
    if (sync) await secure.sync('c');
    final m = await secure.read({...relay.rows[id]!, 'sealed': relay.archive['$user/$id']});
    return m['locked'] == true ? null : m;
  }

  Future<String?> text(String id) async => (await see(id))?['body'] as String?;
}

void main() {
  late Directory home;
  late Relay relay;
  final phones = <Phone>[];

  Future<Phone> phone(String user, {bool forged = false}) async {
    final p = await Phone.make(relay, user, home, forged: forged);
    phones.add(p);
    return p;
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'db': '7' * 64});
    home = Directory.systemTemp.createTempSync('galinka-secure');
    relay = Relay();
  });

  tearDown(() async {
    for (final p in phones) {
      await p.close();
    }
    phones.clear();
    Store.home = null;
    home.deleteSync(recursive: true);
  });

  test('личный чат: текст, ответ, правка, реакция, второе устройство и архив', () async {
    relay.members.addAll(['anna', 'boris']);
    final a = await phone('anna'), b = await phone('boris');
    await a.secure.enable('c');
    await b.secure.enable('c'); // собеседник опоздал — не ошибка
    await a.secure.send('c', 'm1', body: 'Привет, Боря');
    expect(await b.text('m1'), 'Привет, Боря');
    await b.secure.send('c', 'm2', body: 'И тебе', reply: {'id': 'm1', 'from': 'anna', 'name': 'Анна', 'text': 'Привет'});
    final m2 = (await a.see('m2'))!;
    expect([m2['body'], (m2['reply'] as Json)['body']], ['И тебе', 'Привет, Боря']);
    // На сервере текста нет.
    expect(jsonEncode([relay.log, relay.rows, relay.archive.values.toList()]), isNot(contains('Привет')));

    await a.secure.edit('c', 'm1', 'Привет, Борис');
    await b.secure.react('c', 'm1', '🔥');
    for (final p in [a, b]) {
      final m = (await p.see('m1'))!;
      expect([m['body'], m['edited_at'] != null, (m['reactions'] as List).single], ['Привет, Борис', true, {'emoji': '🔥', 'count': 1, 'mine': p == b}]);
    }
    await b.secure.react('c', 'm1', '');
    expect((await a.see('m1'))!['reactions'], isEmpty);
    // Чужое не исправить: ни кнопкой, ни настоящим сообщением в группу.
    await expectLater(b.secure.edit('c', 'm1', 'Борис молодец'), throwsA(isA<ApiError>()));

    // Новый телефон Ани читает старое из архива, а новое — сам, хотя был не в сети, когда его добавили.
    await pumpEventQueue();
    final a2 = await phone('anna');
    expect((await a2.see('m1', sync: false))!['body'], 'Привет, Борис');
    expect((await a2.see('m2', sync: false))!['body'], 'И тебе');
    await b.secure.send('c', 'm3', body: 'Всем устройствам');
    expect([await a.text('m3'), await a2.text('m3')], ['Всем устройствам', 'Всем устройствам']);
    await a2.secure.send('c', 'm4', body: 'С нового');
    expect([await a.text('m4'), await b.text('m4')], ['С нового', 'С нового']);
  });

  test('гонка, потерянные ответы, перезапуск и потерянная группа', () async {
    relay.members.addAll(['anna', 'boris']);
    final a = await phone('anna'), b = await phone('boris');
    await a.secure.enable('c');
    await a.secure.send('c', 'm1', body: 'раз');
    await b.secure.sync('c');

    // Новое устройство добавляют оба сразу.
    final a2 = await phone('anna');
    relay.race = () => b.secure.send('c', 'm2', body: 'от Бори');
    await a.secure.send('c', 'm3', body: 'от Ани');
    expect([await a2.text('m2'), await a2.text('m3'), await b.text('m3'), await a.text('m2')], ['от Бори', 'от Ани', 'от Ани', 'от Бори']);

    // Сервер принял сообщение, ответ потерялся: повтор не создаёт двойника.
    relay.lost = 'POST /chats/c/messages';
    await expectLater(a.secure.send('c', 'm4', body: 'один раз'), throwsA(isA<ApiError>()));
    await a.secure.send('c', 'm4', body: 'один раз');
    expect(relay.log.where((e) => e['message'] == 'm4'), hasLength(1));
    expect(await b.text('m4'), 'один раз');

    // То же с изменением состава, да ещё и с перезапуском приложения.
    final b2 = await phone('boris');
    relay.lost = 'POST /chats/c/secure/commits';
    await expectLater(a.secure.send('c', 'm5', body: 'после сбоя'), throwsA(isA<ApiError>()));
    await a.close();
    await a.open();
    await a.secure.send('c', 'm5', body: 'после сбоя');
    expect([await b.text('m5'), await b2.text('m5'), await a2.text('m5')], everyElement('после сбоя'));

    // База пропала, ключи целы: устройство возвращается в группу само, прежнее читает из архива.
    await pumpEventQueue();
    await b.close();
    await b.open(fresh: true);
    expect(await b.text('m5'), 'после сбоя');
    await a.secure.send('c', 'm6', body: 'ты снова тут');
    expect(await b.text('m6'), 'ты снова тут');
    await b.secure.send('c', 'm7', body: 'да');
    expect([await a.text('m7'), await a2.text('m7'), await b2.text('m7')], everyElement('да'));
  });

  test('файлы: описание и ключ едут внутри, альбом уходит разом, лишнее отбрасывается', () async {
    relay.members.addAll(['anna', 'boris']);
    final a = await phone('anna'), b = await phone('boris');
    await a.secure.enable('c');
    Json file(int n) => {
          'id': '0000000$n-0000-4000-8000-000000000000', 'key': base64Encode(List.filled(32, n)), 'name': 'Фото $n.jpg', 'mime': 'image/jpeg', 'size': n,
          'as_file': false, 'width': 4, 'height': 3, 'thumb': 'data:image/png;base64,AAAA',
        };
    await a.secure.send('c', 'p2', body: 'Закат', reply: {'id': 'x', 'from': 'boris', 'name': 'Борис', 'text': 'Покажи'}, files: [(id: 'p1', file: file(1)), (id: 'p2', file: file(2))]);
    final m1 = (await b.see('p1'))!, m2 = (await b.see('p2'))!;
    expect([m1['body'], m2['body'], (m1['reply'] as Json)['body'], m2['reply']], ['', 'Закат', 'Покажи', null]);
    expect([m1['file'], m2['file']], [file(1), file(2)]);
    expect((await a.see('p1'))!['file'], file(1));
    for (final open in ['Фото', 'jpeg', file(1)['key'] as String]) {
      expect(jsonEncode([relay.log, relay.rows, relay.archive.values.toList()]), isNot(contains(open)));
    }
    // Правка подписи не теряет снимок.
    await a.secure.edit('c', 'p2', 'Рассвет');
    expect([(await b.see('p2'))!['body'], (await b.see('p2'))!['file']], ['Рассвет', file(2)]);
    // Файл, который приписал сервер, не показываем.
    await a.secure.send('c', 'm1', body: 'Просто текст');
    relay.rows['m1']!['file'] = file(3);
    expect((await b.see('m1'))!['file'], isNull);

    final odd = Secure.cleanFile({...file(1), 'name': '../../x\u0000.sh', 'thumb': 'data:image/png;base64,!', 'waveform': [99, 'x'], 'seconds': -1, 'evil': 1});
    expect([odd['name'], odd['thumb'], odd['waveform'], odd['seconds'], odd['evil']], ['.._.._x_.sh', null, [31, 0], null, null]);
    expect(() => Secure.cleanFile({...file(1), 'id': '../avatars/1'}), throwsFormatException);
    expect(() => Secure.cleanFile({...file(1), 'key': 'AAAA'}), throwsFormatException);
  });

  test('группа: вышедший не читает новое, вступивший — старое, чужое устройство не попадает', () async {
    relay.members.addAll(['anna', 'boris', 'clara']);
    final a = await phone('anna'), b = await phone('boris'), c = await phone('clara');
    await a.secure.enable('c');
    await a.secure.send('c', 'm1', body: 'всем');
    expect([await b.text('m1'), await c.text('m1')], ['всем', 'всем']);
    relay.members.remove('clara');
    await b.secure.send('c', 'm2', body: 'без Клары');
    expect([await a.text('m2'), await c.text('m2')], ['без Клары', null]);
    relay.members.addAll(['clara', 'dima']);
    final d = await phone('dima');
    await a.secure.send('c', 'm3', body: 'снова все');
    expect([await b.text('m3'), await c.text('m3'), await d.text('m3')], everyElement('снова все'));
    expect([await d.text('m1'), await d.text('m2'), await c.text('m2')], everyElement(null));

    // Сервер подсовывает Боре устройство, которое Боря не подписывал.
    await phone('boris', forged: true);
    await expectLater(a.secure.send('c', 'm4', body: 'секрет'), throwsA(isA<ApiError>()));
    expect(relay.rows.containsKey('m4'), isFalse);
    // И новый главный ключ вместе с ним.
    Phone.master['boris'] = await Ed25519().newKeyPair();
    await phone('boris');
    await expectLater(a.secure.send('c', 'm4', body: 'секрет'), throwsA(isA<ApiError>()));
    expect(relay.rows.containsKey('m4'), isFalse);
    Phone.master.remove('boris');
  });

  test('сервер врёт: чужой автор, другой номер, порча, повтор и старый архив', () async {
    relay.members.addAll(['anna', 'boris']);
    final a = await phone('anna'), b = await phone('boris');
    await a.secure.enable('c');
    await a.secure.send('c', 'm1', body: 'переведи сто');
    await a.secure.send('c', 'm2', body: 'шутка');
    relay.rows['m1']!['sender_id'] = 'clara';
    final real = relay.log.firstWhere((e) => e['message'] == 'm2');
    final broken = base64Decode(real['data'] as String);
    broken[broken.length - 1] ^= 1;
    relay
      ..add({...real, 'n': relay.log.length + 1, 'message': 'x'}) // то же сообщение под другим номером
      ..add({...real, 'n': relay.log.length + 1, 'message': 'y', 'data': base64Encode(broken)});
    for (final id in ['x', 'y']) {
      relay.rows[id] = {...relay.rows['m2']!, 'id': id};
    }
    expect([await b.text('m1'), await b.text('m2'), await b.text('x'), await b.text('y')], [null, 'шутка', null, null]);
    // Всё это не помешало разговору.
    await a.secure.send('c', 'm3', body: 'дальше');
    expect(await b.text('m3'), 'дальше');
    // Чужая копия в архиве под своим именем.
    relay.archive['boris/m3'] = relay.archive['anna/m3']!..['n'] = 999;
    expect(await b.text('m3'), 'дальше');
  });
}
