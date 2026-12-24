import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, FileSystemException;
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/api.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/attach.dart';
import 'package:messenger/auth.dart';
import 'package:messenger/conversation.dart';
import 'package:messenger/home.dart';
import 'package:messenger/live.dart';
import 'package:messenger/media.dart';
import 'package:messenger/prefs.dart';
import 'package:messenger/profile.dart';
import 'package:messenger/search.dart';
import 'package:messenger/settings.dart';
import 'package:messenger/store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Поддельный сервер: столько Galinka, сколько нужно этим тестам.
class FakeServer {
  final events = StreamController<List<int>>.broadcast();
  final sent = <Map<String, dynamic>>[], log = <String>[];
  final messages = <Map<String, dynamic>>[msg('m1', 'u2', 'Привет с сервера', 1)];
  bool online = true, revoked = false;

  /// Загрузки: что пришло. [lost] — столько ответов на части потеряется после приёма.
  final uploads = <String, List<int>>{};
  int lost = 0;

  /// Ключи аккаунта и устройства по токенам; null — сервер о них не знает.
  Map<String, dynamic>? keys;
  String token = 'секрет';

  /// Что сервер говорит о шифровании чата.
  bool encrypted = false;

  /// Чем этот чат отличается от обычного личного.
  Map<String, dynamic> chat = {};

  /// Ответы, нужные одному тесту: `METHOD /путь` → (код, тело). Что пришло в запросах — в [asked].
  final answers = <String, (int, Object?)>{};
  final asked = <(String, Map<String, dynamic>)>[];

  static Map<String, dynamic> msg(String id, String from, String body, int minute, {String? nonce}) => {
        'id': id, 'chat_id': 'c1', 'sender_id': from, 'body': body, 'nonce': nonce, 'read_by': 0, 'reactions': <dynamic>[],
        'created_at': DateTime.utc(2026, 1, 2, 10, minute).toIso8601String(),
        'sender': {'id': from, 'name': from == 'u1' ? 'Кирилл' : 'Маша'},
      };

  void push(Map<String, dynamic> e) => events.add(utf8.encode('data: ${jsonEncode(e)}\n\n'));

  http.Client get client => MockClient.streaming((r, body) async {
        final path = r.url.path, raw = await body.toBytes(), text = utf8.decode(raw, allowMalformed: true);
        log.add('${r.method} $path');
        http.StreamedResponse reply(int status, Object? data) => http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(data))), status);
        if (!online) throw http.ClientException('нет сети');
        if (path == '/api/auth/login') {
          final ok = (jsonDecode(text) as Map)['password'] == 'верный-пароль';
          expectSync(r.headers['X-Session'], 'token');
          return ok ? reply(200, {'id': 'u1', 'name': 'Кирилл', 'username': 'kirill', 'token': token}) : reply(401, {'error': 'Неверный логин или пароль.'});
        }
        if (r.headers['Authorization'] != 'Bearer $token' || revoked) return reply(401, {'error': 'Войдите снова.'});
        final what = '${r.method} ${path.replaceFirst('/api', '')}';
        if (r.method != 'GET' && text.startsWith('{')) asked.add((what, jsonDecode(text) as Map<String, dynamic>));
        if (answers[what] case (final int status, final data)) return reply(status, data);
        if (path == '/api/events') {
          scheduleMicrotask(() => push({'type': 'connected'}));
          return http.StreamedResponse(events.stream, 200);
        }
        if (keys case final k? when path == '/api/me/keys' || path == '/api/me/devices') {
          final devices = k['devices'] as List;
          if (r.method == 'GET') return reply(200, {...k, 'devices': [for (final d in devices) {...d as Map, 'current': d['token'] == token}]});
          final b = jsonDecode(text) as Map<String, dynamic>, first = path.endsWith('keys');
          if (first == (k['master'] != null)) return reply(409, {'error': 'Ключи уже созданы.'});
          if (first) k.addAll({'master': b['master'], 'backup': b['backup']});
          devices.add({...(first ? b['device'] as Map : b), 'token': token});
          return reply(201, {'ok': true});
        }
        if (path == '/api/chats') {
          return reply(200, [
            {
              'id': 'c1', 'kind': 'direct', 'title': 'Маша', 'member_count': 2, 'unread': 1, 'created_at': '2026-01-01T00:00:00Z', 'encrypted': encrypted,
              'peer': {'id': 'u2', 'name': 'Маша', 'username': 'masha', 'seen': 'online'}, 'last_message': messages.last,
              ...chat,
            },
          ]);
        }
        if (path == '/api/chats/c1/messages' && r.method == 'GET') {
          final before = messages.indexWhere((m) => m['id'] == r.url.queryParameters['before']);
          final upTo = before < 0 ? messages : messages.sublist(0, before);
          return reply(200, upTo.sublist(upTo.length > 60 ? upTo.length - 60 : 0));
        }
        if (path == '/api/chats/c1/messages') {
          sent.add(jsonDecode(text) as Map<String, dynamic>);
          return reply(201, {'id': 'mine${sent.length}'});
        }
        if (path == '/api/chats/c1/uploads') {
          final id = 'f${uploads.length + 1}';
          uploads[id] = [];
          return reply(201, {'id': id, 'offset': 0});
        }
        if (path.startsWith('/api/uploads/')) {
          final id = r.url.pathSegments[2], got = uploads[id]!;
          if (r.method == 'GET') return reply(200, {'id': id, 'offset': got.length, 'file': null});
          if (r.method == 'PUT') {
            if (r.url.queryParameters['offset'] != '${got.length}') return reply(409, {'error': 'Не с того места', 'offset': got.length});
            got.addAll(raw);
            if (lost > 0 && lost-- > 0) throw http.ClientException('ответ потерялся');
            return reply(200, {'offset': got.length});
          }
          return reply(201, {'id': id});
        }
        return reply(200, {'ok': true});
      });
}

Future<FakeServer> start(WidgetTester t, Widget screen) async {
  SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  FlutterSecureStorage.setMockInitialValues({});
  t.view.physicalSize = const Size(1800, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final server = FakeServer();
  Api.server = 'http://galinka.test';
  Api.client = server.client;
  final home = Store.home = Directory.systemTemp.createTempSync('galinka-live');
  addTearDown(() {
    Api.server = '';
    Api.token = null;
    Live.i = null;
    Store.home = null;
    try {
      home.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows не отдаёт файл, который ещё пишется; папка временная.
    }
  });
  final a = await Appearance.load();
  await t.pumpWidget(AppearanceHost(appearance: a, builder: (_, p) => MaterialApp(home: screen)));
  await t.pump(const Duration(seconds: 1));
  return server;
}

/// Дать сети и анимациям пройти; pumpAndSettle не ждёт ответов.
Future<void> settle(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> signIn(WidgetTester t) async {
  final done = Live.signIn('kirill', 'верный-пароль');
  await settle(t, 15);
  await done;
  expect(Live.i!.chats, hasLength(1));
}

Future<void> finish(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  final out = Live.signOut();
  await t.pump(const Duration(seconds: 1));
  await out;
  await t.pump(const Duration(minutes: 2));
}

/// Экран поверх пустого: видно, закрылся ли он сам.
Future<void> open(WidgetTester t, Widget screen) async {
  await t.pumpWidget(AppearanceHost(appearance: await Appearance.load(), builder: (_, p) => const MaterialApp(home: Scaffold())));
  t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => screen));
  await settle(t);
}

void main() {
  test('ссылки, упоминания, приглашения, пояс и устройство', () {
    String links(String s) => [for (final p in textParts(s)) if (p.link != null) p.text].join(' ');
    expect(links('Смотри https://a.ru/x, и (https://b.ru/y).'), 'https://a.ru/x https://b.ru/y');
    expect(links('https://ru.wikipedia.org/wiki/Чай_(напиток)), дальше'), 'https://ru.wikipedia.org/wiki/Чай_(напиток)');
    expect(links('http:// и просто a.ru'), '');
    const text = 'Эй, @masha: https://a.ru/?q=1! Почта a@b';
    expect(textParts(text).map((p) => p.text).join(), text); // ни одна буква не пропала
    expect([for (final p in textParts(text)) if (p.mention) p.text].first, '@masha');
    expect(inviteToken('https://g.ru/app?join=abcdefghij0123456789_-'), 'abcdefghij0123456789_-');
    expect(inviteToken('https://g.ru/app?join=short'), isNull);
    expect(zoneName(const Duration(hours: 3)), 'Etc/GMT-3');
    expect(zoneName(const Duration(hours: -5)), 'Etc/GMT+5');
    expect(zoneName(Duration.zero), 'Etc/GMT');
    final edge = deviceOf('Mozilla/5.0 (Windows NT 10.0) AppleWebKit/537.36 Chrome/150 Safari/537.36 Edg/150');
    expect((edge.name, edge.about, edge.phone), ('Edge', 'Браузер, Windows', false));
    expect(deviceOf('').name, 'Неизвестное устройство');
  });

  testWidgets('настройки аккаунта: несколько нажатий — один запрос, отказ возвращает прежнее', (t) async {
    final server = await start(t, const SizedBox());
    server.answers['GET /me'] = (200, {'id': 'u1', 'name': 'Кирилл', 'show_last_seen': true, 'group_invites': 'nobody', 'notify_direct': true, 'notify_groups': true, 'notify_preview': 'full', 'mention_policy': 'all', 'quiet_from': null, 'quiet_to': null});
    await signIn(t);
    await settle(t);
    expect(server.log, isNot(contains('PATCH /api/me/settings'))); // прежние здешние значения поверх серверных не ушли
    expect(Prefs.i.get<String>('p_groups'), 'nobody'); // с сервера
    server.answers['PATCH /me/settings'] = (200, {'show_last_seen': false, 'notify_groups': false});
    Prefs.i
      ..set('p_last_seen', 'nobody')
      ..set('n_groups', false);
    await settle(t);
    expect(server.asked.where((a) => a.$1 == 'PATCH /me/settings').single.$2, {'show_last_seen': false, 'notify_groups': false});

    final refused = <String>[];
    final sub = Live.i!.events.where((e) => e['type'] == 'settings').listen((e) => refused.add(e['error'] as String));
    server.answers['PATCH /me/settings'] = (400, {'error': 'Нельзя.'});
    Prefs.i.set('n_private', false);
    await settle(t);
    expect(refused, ['Нельзя.']);
    expect(Prefs.i.get<bool>('n_private'), isTrue);
    sub.cancel();
    await finish(t);
  });

  testWidgets('устройства: чужой сеанс видно и можно завершить', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    Map<String, dynamic> session(String id, String agent, bool current) => {'id': id, 'user_agent': agent, 'current': current, 'created_at': '2026-01-01T00:00:00Z', 'last_seen_at': '2026-01-02T00:00:00Z'};
    server.answers['GET /me/sessions'] = (200, [session('s1', 'Galinka/1', true), session('s2', 'Mozilla/5.0 (Windows NT 10.0) Firefox/150', false)]);
    await open(t, const SettingsScreen());
    await t.tap(find.text('Устройства'));
    await settle(t);
    expect(find.text('Firefox'), findsOneWidget);
    server.answers['GET /me/sessions'] = (200, [session('s1', 'Galinka/1', true)]);
    await t.tap(find.byTooltip('Завершить сеанс: Firefox'));
    await settle(t);
    await t.tap(find.text('Завершить'));
    await settle(t);
    expect(server.log, contains('DELETE /api/me/sessions/s2'));
    expect(find.text('Firefox'), findsNothing);
    await finish(t);
  });

  testWidgets('смена пароля: короткий не уходит, отказ сервера виден, успех закрывает экран', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    await open(t, const SettingsScreen());
    await t.tap(find.text('Конфиденциальность'));
    await settle(t);
    await t.tap(find.text('Сменить пароль'));
    await settle(t);
    Future<void> save(String next) async {
      await t.enterText(find.byType(TextField).first, 'прежний-пароль');
      await t.enterText(find.byType(TextField).last, next);
      await t.tap(find.text('Сменить пароль').last);
      await settle(t);
    }

    await save('короткий');
    expect(find.text('Новый пароль короче 10 знаков'), findsOneWidget);
    expect(server.log, isNot(contains('POST /api/me/password')));
    server.answers['POST /me/password'] = (403, {'error': 'Текущий пароль не подошёл.'});
    await save('новый-длинный-пароль');
    expect(find.text('Текущий пароль не подошёл.'), findsOneWidget);
    server.answers.remove('POST /me/password');
    await save('новый-длинный-пароль');
    expect(find.text('Пароль изменён'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await finish(t);
  });

  testWidgets('вложения в профиле догружаются при прокрутке', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    Map<String, dynamic> file(int n) => {
          ...FakeServer.msg('f$n', 'u2', '', 1), 'cursor': 'c$n',
          'file': {'id': 'x$n', 'name': 'Файл $n.pdf', 'size': 10, 'mime': 'application/pdf'},
        };
    server.answers['GET /chats/c1/media'] = (200, {'items': [for (var n = 0; n < 60; n++) file(n)], 'more': true});
    await open(t, ProfileScreen(chat: Live.i!.chats.single, messages: const []));
    await t.tap(find.text('Файлы'));
    await settle(t);
    server.answers['GET /chats/c1/media'] = (200, {'items': [file(60)], 'more': false});
    await t.scrollUntilVisible(find.text('Файл 60.pdf'), 600, scrollable: find.byType(Scrollable).first);
    expect(find.text('Файл 60.pdf'), findsOneWidget);
    await finish(t);
  });

  testWidgets('непрочитанное: черта над первым новым, прочитано только то, что на экране', (t) async {
    final server = await start(t, const SizedBox());
    server.messages.setAll(0, [FakeServer.msg('h0', 'u2', 'Строка 0', 0)]);
    server.messages.addAll([for (var n = 1; n < 58; n++) FakeServer.msg('h$n', 'u2', 'Строка $n', n)]);
    server.chat = {'read_at': DateTime.utc(2026, 1, 2, 10, 9).toIso8601String(), 'unread': 48};
    await signIn(t);
    await open(t, ConversationScreen(chat: Live.i!.chats.single));
    await settle(t);
    expect(find.text('Новые сообщения'), findsOneWidget);
    expect(find.textContaining('Строка 10', findRichText: true), findsOneWidget);
    String read() => server.asked.lastWhere((a) => a.$1 == 'POST /chats/c1/read').$2['lastMessageId'] as String;
    expect(read(), isNot('h57'));
    await t.tap(find.byTooltip('К последним сообщениям'));
    await settle(t);
    expect(find.textContaining('Строка 57', findRichText: true), findsOneWidget);
    expect(read(), 'h57');
    await finish(t);
  });

  testWidgets('удаление: у всех или у себя, «Вернуть» возвращает', (t) async {
    final server = await start(t, const SizedBox());
    server.messages.add(FakeServer.msg('m2', 'u1', 'Моё', 2));
    await signIn(t);
    await open(t, ConversationScreen(chat: Live.i!.chats.single));
    Future<void> delete(String text) async {
      await t.longPress(find.textContaining(text, findRichText: true).first);
      await settle(t);
      await t.tap(find.text('Удалить'));
      await settle(t);
    }

    await delete('Привет');
    expect(find.text('Удалить у всех'), findsNothing); // чужое — только у себя
    await t.tapAt(const Offset(20, 20));
    await settle(t);
    await delete('Моё');
    await t.tap(find.text('Удалить у всех'));
    await settle(t, 10);
    expect(server.log, contains('DELETE /api/chats/c1/messages/m2'));
    expect(find.textContaining('Моё', findRichText: true), findsNothing);
    await t.tap(find.text('Вернуть'));
    await settle(t, 5);
    expect(server.log, contains('POST /api/chats/c1/messages/m2/restore'));
    server.push({'type': 'message', 'chatId': 'c1', 'message': server.messages.last});
    await settle(t);
    expect(find.textContaining('Моё', findRichText: true), findsOneWidget);
    await finish(t);
  });

  testWidgets('черновик: уходит на сервер после паузы, из зашифрованного чата — никогда', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    Iterable<Object?> told() => [for (final a in server.asked) if (a.$1 == 'PUT /chats/c1/draft') a.$2['draft']];
    await open(t, ConversationScreen(chat: Live.i!.chats.single));
    await t.enterText(find.byType(TextField), 'Не дописал');
    await settle(t);
    expect(told(), ['Не дописал']);
    expect(Live.i!.chats.single.draft, 'Не дописал');
    server.push({'type': 'draft', 'chatId': 'c1', 'draft': 'С телефона'});
    await settle(t);
    expect(find.text('С телефона'), findsOneWidget);

    await t.enterText(find.byType(TextField), '');
    await settle(t);
    server
      ..encrypted = true
      ..keys = {'master': 'чужой', 'backup': '', 'devices': <dynamic>[]};
    await Live.i!.reload();
    await settle(t);
    final before = told().length;
    await Live.i!.saveDraft('c1', 'тайна');
    await settle(t);
    expect(told(), hasLength(before));
    expect(Live.i!.chats.single.draft, 'тайна'); // на устройстве он есть
    await finish(t);
  });

  testWidgets('вышли из группы — закрываются профиль и чат, но не то, что под ними', (t) async {
    final server = await start(t, const SizedBox());
    server.chat = {'kind': 'group', 'title': 'Дача', 'owner_id': 'u2', 'peer': null, 'member_count': 2};
    server.answers['GET /chats/c1/members'] = (200, [{'id': 'u1', 'name': 'Кирилл'}, {'id': 'u2', 'name': 'Маша'}]);
    await signIn(t);
    await open(t, ConversationScreen(chat: Live.i!.chats.single));
    await t.tap(find.bySemanticsLabel('Профиль').last);
    await settle(t);
    await t.ensureVisible(find.text('Покинуть группу'));
    await t.tap(find.text('Покинуть группу'));
    await settle(t);
    await t.tap(find.text('Покинуть'));
    server.push({'type': 'refresh', 'chatId': 'c1', 'removedUserId': 'u1'}); // событие обгоняет ответ
    await settle(t);
    expect(server.log, contains('DELETE /api/chats/c1/members/u1'));
    expect(find.byType(ConversationScreen), findsNothing);
    expect(t.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
    expect(find.byType(Scaffold), findsOneWidget);
    await finish(t);
  });

  testWidgets('убрали из группы — её чат закрывается', (t) async {
    final server = await start(t, const SizedBox());
    server.chat = {'kind': 'group', 'title': 'Дача', 'owner_id': 'u2', 'peer': null, 'member_count': 2};
    await signIn(t);
    await open(t, ConversationScreen(chat: Live.i!.chats.single));
    server.push({'type': 'refresh', 'chatId': 'c1', 'removedUserId': 'u2'});
    await settle(t);
    expect(find.byType(ConversationScreen), findsOneWidget); // ушёл кто-то другой
    server.push({'type': 'refresh', 'chatId': 'c1', 'removedUserId': 'u1'});
    await settle(t);
    expect(find.byType(ConversationScreen), findsNothing);
    await finish(t);
  });

  testWidgets('вход: отказ сервера виден, верный пароль открывает чаты с сервера', (t) async {
    final server = await start(t, const AuthScreen(register: false));
    await t.enterText(find.byType(TextField), 'Kirill');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'не тот пароль');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(find.text('Неверный логин или пароль.'), findsOneWidget);
    expect(Live.i, isNull);
    await t.enterText(find.byType(TextField).last, 'верный-пароль');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t, 50);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Маша'), findsOneWidget);
    expect(find.text('Привет с сервера'), findsOneWidget);
    expect(find.text('Пятница у Дениса'), findsNothing); // демо-чатов после входа нет
    expect(server.log, contains('GET /api/events'));
    await finish(t);
  });

  testWidgets('зашифрованный чат без кода: текст не уходит, даже если сервер передумал', (t) async {
    final server = await start(t, const HomeScreen());
    server
      ..encrypted = true
      ..keys = {'master': 'чужой', 'backup': '', 'devices': <dynamic>[]};
    server.messages.add({...FakeServer.msg('m2', 'u2', 'Обновите Galinka', 2), 'secure': true, 'sealed': null});
    await signIn(t);
    await settle(t);
    final live = Live.i!;
    expect(live.wantsCode, isTrue);
    expect(live.chats.single.last, 'Новое сообщение');
    expect((await live.history('c1')).msgs.last.text, contains('Введите код'));
    live.send('c1', 'тайна');
    await settle(t);
    server.encrypted = false;
    await live.reload();
    live.send('c1', 'ещё тайна');
    await settle(t);
    expect(live.outbox['c1']!.map((m) => m.state), everyElement(Sent.failed));
    expect(server.sent, isEmpty);
    await finish(t);
  });

  testWidgets('переписка: отправка, своё эхо без двойника, чужое сообщение, удаление', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    await t.pumpWidget(AppearanceHost(appearance: await Appearance.load(), builder: (_, p) => MaterialApp(home: ConversationScreen(chat: Live.i!.chats.single))));
    await settle(t);
    expect(find.textContaining('Привет с сервера', findRichText: true), findsOneWidget);
    expect(server.log, contains('POST /api/chats/c1/read'));

    await t.enterText(find.byType(TextField), 'Ответ');
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.send);
    await settle(t);
    if (server.sent.isEmpty) {
      // Enter в настройках по умолчанию переносит строку: отправляет кнопка.
      await t.tap(find.bySemanticsLabel('Отправить'));
      await settle(t);
    }
    expect(server.sent.single['body'], 'Ответ');
    server.push({'type': 'message', 'chatId': 'c1', 'message': FakeServer.msg('mine1', 'u1', 'Ответ', 5, nonce: server.sent.single['nonce'] as String)});
    server.push({'type': 'message', 'chatId': 'c1', 'message': FakeServer.msg('m2', 'u2', 'Вижу', 6)});
    await settle(t);
    expect(find.textContaining('Ответ', findRichText: true), findsOneWidget);
    expect(find.textContaining('Вижу', findRichText: true), findsOneWidget);

    server.push({'type': 'refresh', 'chatId': 'c1', 'deletedId': 'm2'});
    await settle(t);
    expect(find.textContaining('Вижу', findRichText: true), findsNothing);
    await finish(t);
  });

  testWidgets('без сети чат сразу открывается из базы, а новое потом встаёт следом', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    await settle(t);
    server.online = false;
    server.events.addError(http.ClientException('обрыв'));
    await settle(t, 3);
    await t.pumpWidget(AppearanceHost(appearance: await Appearance.load(), builder: (_, p) => MaterialApp(home: ConversationScreen(chat: Live.i!.chats.single))));
    expect(find.textContaining('Привет с сервера', findRichText: true), findsOneWidget); // в первом же кадре
    await t.pumpWidget(AppearanceHost(appearance: await Appearance.load(), builder: (_, p) => MaterialApp(home: SearchScreen(chats: Live.i!.chats, onOpen: (_, {focus}) {}))));
    await t.enterText(find.byType(TextField), 'с сервера');
    await settle(t);
    expect(find.textContaining('Привет с сервера', findRichText: true), findsOneWidget);
    expect(find.text('Не получилось поискать'), findsNothing);
    await t.pumpWidget(AppearanceHost(appearance: await Appearance.load(), builder: (_, p) => MaterialApp(home: ConversationScreen(chat: Live.i!.chats.single))));
    server.messages.add(FakeServer.msg('m2', 'u2', 'Пока вас не было', 7));
    server.online = true;
    await settle(t, 100);
    expect(find.textContaining('Привет с сервера', findRichText: true), findsOneWidget);
    expect(find.textContaining('Пока вас не было', findRichText: true), findsOneWidget);
    await finish(t);
  });

  testWidgets('долистали до края без сети — старое догружается, когда появляется связь', (t) async {
    final server = await start(t, const SizedBox());
    server.messages.setAll(0, [FakeServer.msg('h0', 'u2', 'Строка 0', 0)]);
    server.messages.addAll([for (var n = 1; n < 90; n++) FakeServer.msg('h$n', 'u2', 'Строка $n', n)]);
    await signIn(t);
    await settle(t);
    server.online = false;
    server.events.addError(http.ClientException('обрыв'));
    await settle(t, 3);
    await t.pumpWidget(AppearanceHost(appearance: await Appearance.load(), builder: (_, p) => MaterialApp(home: ConversationScreen(chat: Live.i!.chats.single))));
    final list = find.byType(AnimatedList);
    for (var i = 0; i < 12; i++) {
      await t.fling(list, const Offset(0, 600), 4000);
      await settle(t, 15);
    }
    expect(find.textContaining('Строка 30', findRichText: true), findsOneWidget);
    server.online = true;
    for (var i = 0; i < 40 && Live.i!.offline; i++) {
      await settle(t, 10);
    }
    await settle(t);
    for (var i = 0; i < 8; i++) {
      await t.fling(list, const Offset(0, 600), 4000);
      await settle(t, 15);
    }
    expect(find.textContaining('Строка 0', findRichText: true), findsOneWidget);
    await finish(t);
  });

  testWidgets('без сети сообщение ждёт и уходит само один раз', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    final live = Live.i!;
    server.online = false;
    server.events.addError(http.ClientException('обрыв'));
    await settle(t, 3);
    expect(live.offline, isTrue);
    live.send('c1', 'Из метро');
    await settle(t, 5);
    expect(server.sent, isEmpty);
    expect(live.outbox['c1']!.single.state, Sent.sending);
    server.online = true;
    await settle(t, 100);
    expect(live.offline, isFalse);
    expect(server.sent.map((m) => m['body']), ['Из метро']);
    expect(live.outbox['c1'], isEmpty);
    await finish(t);
  });

  testWidgets('обновление, которое перебили, дожидается свежего списка', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    final live = Live.i!;
    server.messages.add(FakeServer.msg('m2', 'u2', 'Свежее', 9));
    String? seen;
    live.reload().then((_) => seen = live.chats.single.last);
    live.reload();
    await settle(t, 3);
    expect(seen, 'Свежее');
    await finish(t);
  });

  testWidgets('файлы: потерянный ответ не портит загрузку, отмена убирает сообщение', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    final live = Live.i!, big = Uint8List.fromList(List.generate(700 * 1024, (i) => i % 251)), small = Uint8List.fromList([1, 2, 3]);
    Outgoing file(Uint8List b) => Outgoing('а.bin', 'application/octet-stream', b, asFile: true);
    server.lost = 1;
    live.post('c1', const Msg('Подпись', ''), [file(big), file(small)]);
    await settle(t, 60);
    expect(server.uploads['f1'], big);
    expect(server.uploads['f2'], small);
    expect(server.sent.single, containsPair('fileIds', ['f1', 'f2']));
    expect(server.sent.single, containsPair('album', true));
    expect(server.sent.single['body'], 'Подпись');

    server.online = false;
    final m = live.post('c1', const Msg('', ''), [file(big)]);
    live.cancel(m.nonce!);
    server.online = true;
    await settle(t, 60);
    expect(server.sent, hasLength(1));
    expect(live.outbox['c1'], isEmpty);
    await finish(t);
  });

  testWidgets('альбом с сервера — одна строка с подписью', (t) async {
    final server = await start(t, const SizedBox());
    Map<String, dynamic> photo(String id, String body, int minute) => {
          ...FakeServer.msg(id, 'u2', body, minute),
          'album_id': 'a1',
          'file': {'id': 'p$id', 'name': 'Фото.jpg', 'mime': 'image/jpeg', 'size': 10},
        };
    server.messages.addAll([photo('m2', '', 2), photo('m3', 'Закат', 3)]);
    await signIn(t);
    await t.pumpWidget(AppearanceHost(appearance: await Appearance.load(), builder: (_, p) => MaterialApp(home: ConversationScreen(chat: Live.i!.chats.single))));
    await settle(t);
    expect(find.byType(PhotoGrid), findsOneWidget);
    expect(t.widget<PhotoGrid>(find.byType(PhotoGrid)).photos, hasLength(2));
    expect(find.textContaining('Закат', findRichText: true), findsOneWidget);
    await finish(t);
  });

  testWidgets('скачивание заканчивается: и удачное, и нет', (t) async {
    Api.server = 'http://galinka.test';
    Api.client = MockClient((_) async => http.Response('', 404));
    addTearDown(() => Api.server = '');
    Object? failed;
    await t.runAsync(() => Media.bytes('/files/нет').timeout(const Duration(seconds: 5)).then<void>((_) {}, onError: (Object e) {
          failed = e;
        }));
    expect(failed, isNotNull);
    expect(failed, isNot(isA<TimeoutException>()));
  });

  test('из JPEG уходит описание съёмки, поворот остаётся', () {
    final tiff = [...ascii.encode('II'), 42, 0, 8, 0, 0, 0, 1, 0, 0x12, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0, 0, ...ascii.encode('GPS 55.75')];
    final exif = [...ascii.encode('Exif'), 0, 0, ...tiff], size = exif.length + 2;
    final rest = [0xff, 0xdb, 0, 4, 1, 2, 0xff, 0xda, 0, 2, 9, 9, 0xff, 0xd9];
    final clean = withoutPlace(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe1, size >> 8, size & 255, ...exif, ...rest]));
    expect(String.fromCharCodes(clean), isNot(contains('GPS')));
    expect(clean.sublist(clean.length - rest.length), rest);
    // Заново очищенный снимок не меняется: записанный поворот читается обратно.
    expect(clean.length, greaterThan(rest.length + 2));
    expect(withoutPlace(clean), clean);
  });

  testWidgets('отозванный сеанс выводит из аккаунта', (t) async {
    final server = await start(t, const SizedBox());
    await signIn(t);
    var expired = false;
    Live.onExpired = () => expired = true;
    addTearDown(() => Live.onExpired = null);
    server.revoked = true;
    Live.i!.refresh();
    await settle(t, 15);
    await settle(t, 3);
    expect(expired, isTrue);
    expect(Live.i, isNull);
    expect(Api.token, isNull);
    await finish(t);
  });
}
