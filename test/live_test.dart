import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/api.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/auth.dart';
import 'package:messenger/conversation.dart';
import 'package:messenger/home.dart';
import 'package:messenger/live.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Поддельный сервер: столько Galinka, сколько нужно этим тестам.
class FakeServer {
  final events = StreamController<List<int>>.broadcast();
  final sent = <Map<String, dynamic>>[], log = <String>[];
  final messages = <Map<String, dynamic>>[msg('m1', 'u2', 'Привет с сервера', 1)];
  bool online = true, revoked = false;

  static Map<String, dynamic> msg(String id, String from, String body, int minute, {String? nonce}) => {
        'id': id, 'chat_id': 'c1', 'sender_id': from, 'body': body, 'nonce': nonce, 'read_by': 0, 'reactions': <dynamic>[],
        'created_at': DateTime.utc(2026, 1, 2, 10, minute).toIso8601String(),
        'sender': {'id': from, 'name': from == 'u1' ? 'Кирилл' : 'Маша'},
      };

  void push(Map<String, dynamic> e) => events.add(utf8.encode('data: ${jsonEncode(e)}\n\n'));

  http.Client get client => MockClient.streaming((r, body) async {
        final path = r.url.path, text = await body.bytesToString();
        log.add('${r.method} $path');
        http.StreamedResponse reply(int status, Object? data) => http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(data))), status);
        if (!online) throw http.ClientException('нет сети');
        if (path == '/api/auth/login') {
          final ok = (jsonDecode(text) as Map)['password'] == 'верный-пароль';
          expectSync(r.headers['X-Session'], 'token');
          return ok ? reply(200, {'id': 'u1', 'name': 'Кирилл', 'username': 'kirill', 'token': 'секрет'}) : reply(401, {'error': 'Неверный логин или пароль.'});
        }
        if (r.headers['Authorization'] != 'Bearer секрет' || revoked) return reply(401, {'error': 'Войдите снова.'});
        if (path == '/api/events') {
          scheduleMicrotask(() => push({'type': 'connected'}));
          return http.StreamedResponse(events.stream, 200);
        }
        if (path == '/api/chats') {
          return reply(200, [
            {
              'id': 'c1', 'kind': 'direct', 'title': 'Маша', 'member_count': 2, 'unread': 1, 'created_at': '2026-01-01T00:00:00Z',
              'peer': {'id': 'u2', 'name': 'Маша', 'username': 'masha', 'seen': 'online'}, 'last_message': messages.last,
            },
          ]);
        }
        if (path == '/api/chats/c1/messages' && r.method == 'GET') return reply(200, messages);
        if (path == '/api/chats/c1/messages') {
          sent.add(jsonDecode(text) as Map<String, dynamic>);
          return reply(201, {'id': 'mine${sent.length}'});
        }
        return reply(200, {'ok': true});
      });
}

Future<FakeServer> start(WidgetTester t, Widget home) async {
  SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  FlutterSecureStorage.setMockInitialValues({});
  t.view.physicalSize = const Size(1800, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final server = FakeServer();
  Api.server = 'http://galinka.test';
  Api.client = server.client;
  addTearDown(() {
    Api.server = '';
    Api.token = null;
    Live.i = null;
  });
  final a = await Appearance.load();
  await t.pumpWidget(AppearanceHost(appearance: a, builder: (_, p) => MaterialApp(home: home)));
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

void main() {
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
