import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'attach.dart';
import 'contacts.dart';
import 'conversation.dart';
import 'home.dart';
import 'prefs.dart';

/// Настоящие чаты: вход, список и сообщения с сервера. [i] — null, пока человек не вошёл (или выбрал «Без входа»):
/// тогда экраны показывают демо-данные.
/// ponytail: всё в памяти; чаты без сети и очередь отправки после перезапуска — с локальной базой Drift.
class Live extends ChangeNotifier {
  Live._(this.me);

  static Live? i;

  /// Сеанс отозван или истёк: приложение возвращается ко входу.
  static VoidCallback? onExpired;

  static const _accountKey = 'account', _tokenKey = 'token';
  static const _secure = FlutterSecureStorage();
  static final _prefs = SharedPreferencesAsync();

  final Json me;
  String get myId => me['id'] as String;

  /// Чаты в порядке сервера: закреплённые сверху, дальше по свежести. Архивные тоже здесь.
  List<ChatPreview> chats = const [];

  /// Список чатов хотя бы раз пришёл.
  bool loaded = false;
  bool offline = false;

  final _events = StreamController<Json>.broadcast();

  /// События сервера и свои: `sent` и `failed` — судьба отправленного сообщения.
  Stream<Json> get events => _events.stream;

  // ——— Вход и выход ———

  static Future<void> signIn(String username, String password) async =>
      _enter(await Api.call('POST', '/auth/login', body: {'username': username, 'password': password}) as Json);

  static Future<void> register({required String username, required String password, required String name, required String invite}) async =>
      _enter(await Api.call('POST', '/auth/register', body: {'username': username, 'password': password, 'name': name, 'invite': invite}) as Json);

  static Future<void> _enter(Json account) async {
    final token = account.remove('token') as String?;
    if (!kIsWeb) {
      // Старый сервер о токенах не знает и вернёт только cookie, которую приложение не хранит.
      if (token == null) throw const ApiError(0, 'Этот сервер пока не поддерживает вход из приложения.');
      await _secure.write(key: _tokenKey, value: token);
      Api.token = token;
    }
    await _prefs.setString(_accountKey, jsonEncode(account));
    _start(account);
  }

  /// Продолжить прошлый сеанс. Сети для этого не нужно: сервер проверит токен при первом запросе.
  static Future<bool> restore() async {
    if (!Api.configured) return false;
    try {
      final account = await _prefs.getString(_accountKey);
      if (account == null) return false;
      if (!kIsWeb) {
        Api.token = await _secure.read(key: _tokenKey);
        if (Api.token == null) return false;
      }
      _start(jsonDecode(account) as Json);
      return true;
    } catch (_) {
      return false; // хранилище недоступно — человек войдёт заново
    }
  }

  static void _start(Json account) {
    i?._stop();
    final live = i = Live._(account);
    live._showMe(account);
    unawaited(live._listen());
  }

  static Future<void> signOut() async {
    final live = i;
    if (live == null) return;
    i = null;
    live._stop();
    // Сначала отзываем токен на сервере; без сети он просто истечёт через 30 дней.
    await Api.call('POST', '/auth/logout', body: const {}).then((_) {}, onError: (_) {});
    await _forget();
  }

  static Future<void> _forget() async {
    Api.token = null;
    for (final k in ['me_name', 'me_login', 'me_about']) {
      Prefs.i.set(k, '');
    }
    await _prefs.remove(_accountKey).catchError((_) {});
    if (!kIsWeb) await _secure.delete(key: _tokenKey).catchError((_) {});
  }

  void _expired() {
    if (i != this) return;
    i = null;
    _stop();
    unawaited(_forget());
    onExpired?.call();
  }

  bool _stopped = false;
  StreamSubscription<Json>? _sub;

  void _stop() {
    _stopped = true;
    // Отмена недооткрытого потока возвращает его ошибку сюда; она уже никому не нужна.
    _sub?.cancel().then((_) {}, onError: (_) {});
    _again?.cancel();
    for (final t in _typingOff.values) {
      t.cancel();
    }
    _events.close();
  }

  /// Карточка профиля в настройках читает имя, логин и «о себе» отсюда.
  void _showMe(Json a) {
    Prefs.i
      ..set('me_name', a['name'] as String? ?? '')
      ..set('me_login', a['username'] as String? ?? '')
      ..set('me_about', a['bio'] as String? ?? Prefs.i.get<String>('me_about'));
  }

  Future<void> saveMe(Json fields) async {
    final a = await call('PATCH', '/me', body: fields) as Json;
    me.addAll(a);
    await _prefs.setString(_accountKey, jsonEncode(me));
    _showMe(me);
  }

  /// Запрос от имени вошедшего: отозванный сеанс возвращает ко входу.
  Future<dynamic> call(String method, String path, {Map<String, String>? query, Object? body}) async {
    try {
      return await Api.call(method, path, query: query, body: body);
    } on ApiError catch (e) {
      if (e.status == 401) _expired();
      rethrow;
    }
  }

  // ——— Живые события ———

  Future<void> _listen() async {
    for (var fails = 0; !_stopped;) {
      final done = Completer<void>();
      Object? error;
      _sub = Api.events().listen(
        (e) {
          fails = 0;
          _onEvent(e);
        },
        onError: (Object e) {
          error = e;
          if (!done.isCompleted) done.complete();
        },
        onDone: () => done.isCompleted ? null : done.complete(),
        cancelOnError: true,
      );
      await done.future;
      if (_stopped) return;
      if (error case ApiError(status: 401)) return _expired();
      fails++;
      if (!offline) {
        offline = true;
        notifyListeners();
      }
      // 1, 2, 4… до 30 секунд между попытками, со случайной добавкой, чтобы после сбоя все не пришли разом.
      await Future<void>.delayed(Duration(milliseconds: math.min(30000, 500 << math.min(fails, 6)) + math.Random().nextInt(500)));
    }
  }

  final _typing = <String, String>{};
  final _typingOff = <String, Timer>{};

  void _onEvent(Json e) {
    final chat = e['chatId'] as String?;
    switch (e['type']) {
      case 'typing' when chat != null:
        _typing[chat] = e['name'] as String? ?? '';
        _typingOff[chat]?.cancel();
        _typingOff[chat] = Timer(const Duration(seconds: 5), () => _stopTyping(chat));
        _applyTyping();
        return;
      case 'connected':
        offline = false;
        _flush();
      case 'message' when chat != null:
        _stopTyping(chat);
    }
    _events.add(e);
    refresh();
  }

  void _stopTyping(String chat) {
    _typingOff.remove(chat)?.cancel();
    if (_typing.remove(chat) != null) _applyTyping();
  }

  void _applyTyping() {
    chats = [for (final c in chats) c.withStatus(_statusOf(c))];
    notifyListeners();
  }

  String? _statusOf(ChatPreview c) => switch (_typing[c.id]) {
        null => null,
        final who => c.group ? '${who.split(' ').first} печатает…' : 'печатает…',
      };

  Timer? _again;
  DateTime _last = DateTime(0);

  /// Перечитать список чатов. Сервер считает непрочитанное сам, поэтому после события проще взять список заново;
  /// не чаще раза в секунду, чтобы бойкая группа не упёрлась в ограничение запросов.
  void refresh() {
    if (_again?.isActive ?? false) return;
    final wait = const Duration(seconds: 1) - DateTime.now().difference(_last);
    _again = Timer(wait.isNegative ? Duration.zero : wait, () {
      _last = DateTime.now();
      reload().catchError((_) {}); // следующая попытка — со следующим событием или подключением
    });
  }

  int _turn = 0;

  late Future<void> _newest;

  Future<void> reload() => _newest = _fetch(++_turn);

  Future<void> _fetch(int turn) async {
    final rows = await call('GET', '/chats') as List;
    if (_stopped) return;
    if (turn != _turn) return _newest; // уже спросили ещё раз: ждём тот ответ, он свежее
    chats = [for (final r in rows) _chat(r as Json)];
    loaded = true;
    notifyListeners();
  }

  ChatPreview? byId(String? id) => chats.where((c) => c.id == id).firstOrNull;

  ChatPreview _chat(Json c) {
    final saved = c['kind'] == 'saved', group = c['kind'] == 'group', peer = c['peer'] as Json?, last = c['last_message'] as Json?;
    final pin = c['pinned_message'] as Json?, name = saved ? 'Избранное' : c['title'] as String? ?? '';
    final text = last == null ? '' : _preview(last);
    final out = ChatPreview(
      name,
      initialsOf(name),
      last == null ? 'Сообщений пока нет' : last['sender_id'] == myId && !saved ? 'Вы: $text' : text,
      shortTime(DateTime.parse((last ?? c)['created_at'] as String)),
      id: c['id'] as String,
      unread: c['unread'] as int? ?? 0,
      mention: (c['unread_mentions'] as int? ?? 0) > 0,
      pinned: c['pinned'] == true,
      muted: c['muted'] == true,
      archived: c['archived'] == true,
      online: peer?['seen'] == 'online',
      saved: saved,
      group: group,
      members: c['member_count'] as int? ?? 1,
      person: peer == null ? null : contactOf(peer),
      lastId: last?['id'] as String?,
      owner: !group || c['owner_id'] == myId,
      pin: pin == null ? null : (id: pin['id'] as String, text: _preview(pin)),
    );
    return out.withStatus(_statusOf(out));
  }

  static Contact contactOf(Json u) => Contact(
        u['name'] as String,
        id: u['id'] as String,
        username: u['username'] as String?,
        bio: u['bio'] as String? ?? '',
        online: u['seen'] == 'online',
        seen: seenText(u['seen'] as String?),
      );

  static String _preview(Json m) {
    final body = m['body'] as String? ?? '', file = m['file'] as Json?;
    if (body.isNotEmpty) return body;
    if (file == null) return m['file_name'] as String? ?? 'Сообщение';
    final mime = file['mime'] as String? ?? '';
    return file['as_file'] == true ? file['name'] as String : mime.startsWith('image/') ? 'Фото' : mime.startsWith('audio/') ? 'Голосовое' : file['name'] as String;
  }

  // ——— Сообщения ———

  Msg message(Json m) {
    final reply = m['reply'] as Json?, sender = m['sender'] as Json, file = m['file'] as Json?, at = DateTime.parse(m['created_at'] as String).toLocal();
    final body = m['body'] as String? ?? '', poll = m['poll'] as Json?;
    String? author(Json s) => s['id'] == myId ? null : s['name'] as String;
    return Msg(
      poll != null ? 'Опрос: ${poll['question']}' : body,
      clock(at),
      id: m['id'] as String,
      nonce: m['nonce'] as String?,
      at: at,
      author: author(sender),
      senderId: sender['id'] as String?,
      read: (m['read_by'] as int? ?? 0) > 0,
      edited: m['edited_at'] != null,
      forwardFrom: m['forwarded_from'] as String?,
      reply: reply == null ? null : Msg(_preview(reply), '', id: reply['id'] as String, author: author(reply['sender'] as Json)),
      // ponytail: вложения пока строкой с именем и размером; снимки и голосовые — вместе с загрузкой файлов.
      file: file == null || body.isNotEmpty ? null : (name: file['name'] as String, size: formatSize(file['size'] as int? ?? 0)),
      reactions: [
        for (final r in (m['reactions'] as List? ?? const []).cast<Json>()) (emoji: r['emoji'] as String, count: r['count'] as int, mine: r['mine'] == true),
      ],
    );
  }

  /// Страница истории, старые сверху. [before] — всё, что раньше этого сообщения; [through] — всё от него до конца.
  Future<({List<Msg> msgs, bool more})> history(String chat, {String? before, String? through, String? q}) async {
    final r = await call('GET', '/chats/$chat/messages', query: {'before': ?before, 'through': ?through, 'q': ?q});
    if (r is Map) return (msgs: [for (final m in r['messages'] as List) message(m as Json)], more: r['hasOlder'] == true);
    return (msgs: [for (final m in r as List) message(m as Json)], more: r.length >= 60);
  }

  /// Ещё не ушедшее, по чатам: переживает закрытие экрана чата.
  final outbox = <String, List<Msg>>{};
  final _sending = <String>{};

  Msg send(String chat, String text, {Msg? reply}) {
    final at = DateTime.now();
    final m = Msg(text, clock(at), at: at, nonce: _uuid(), reply: reply, state: Sent.sending);
    (outbox[chat] ??= []).add(m);
    unawaited(_drain(chat));
    return m;
  }

  /// Повторить то, что не ушло.
  void retry(String chat, Msg m) {
    final box = outbox[chat], i = box?.indexWhere((x) => x.nonce == m.nonce) ?? -1;
    if (i < 0) return;
    box![i] = box[i].copyWith(state: Sent.sending);
    _events.add({'type': 'sending', 'chatId': chat, 'nonce': m.nonce});
    unawaited(_drain(chat));
  }

  void drop(String chat, Msg m) => outbox[chat]?.removeWhere((x) => x.nonce == m.nonce);

  void _flush() => [...outbox.keys].forEach(_drain);

  /// Сообщения чата уходят по одному, в порядке написания. Повтор безопасен: сервер узнаёт сообщение по nonce.
  Future<void> _drain(String chat) async {
    if (!_sending.add(chat)) return;
    try {
      while (!_stopped) {
        final m = outbox[chat]?.where((x) => x.state == Sent.sending).firstOrNull;
        if (m == null) return;
        try {
          final r = await call('POST', '/chats/$chat/messages', body: {'body': m.text, 'nonce': m.nonce, 'replyTo': ?m.reply?.id}) as Json;
          drop(chat, m);
          if (!_stopped) _events.add({'type': 'sent', 'chatId': chat, 'nonce': m.nonce, 'id': r['id']});
        } on ApiError catch (e) {
          if (_stopped) return;
          if (e.status == 0) {
            // Без связи сообщение ждёт и уходит само; одиночный сбой — просто ещё одна попытка.
            if (offline) return;
            await Future<void>.delayed(const Duration(seconds: 2));
            continue;
          }
          final box = outbox[chat]!, i = box.indexWhere((x) => x.nonce == m.nonce);
          if (i >= 0) box[i] = box[i].copyWith(state: Sent.failed);
          _events.add({'type': 'failed', 'chatId': chat, 'nonce': m.nonce, 'error': e.message});
        }
      }
    } finally {
      _sending.remove(chat);
    }
  }

  Future<void> read(String chat, String messageId) => call('POST', '/chats/$chat/read', body: {'lastMessageId': messageId});

  Future<void> prefs(ChatPreview c, {bool? pinned, bool? muted, bool? archived}) =>
      call('PATCH', '/chats/${c.id}/preferences', body: {'pinned': ?pinned, 'muted': ?muted, 'archived': ?archived});

  // ——— Люди ———

  /// Собеседники из личных чатов — это и есть контакты.
  List<Contact> get contacts => [for (final c in chats) ?c.person];

  Future<List<Contact>> people(String q) async =>
      q.length < 2 ? const [] : [for (final u in await call('GET', '/users', query: {'q': q}) as List) contactOf(u as Json)];

  Future<List<Contact>> members(String chat) async => [
        for (final u in await call('GET', '/chats/$chat/members') as List)
          if ((u as Json)['id'] != myId) contactOf(u),
      ];

  /// Личный чат с человеком: сервер отдаёт прежний, если он уже есть.
  Future<ChatPreview> direct(Contact c) => _create({'kind': 'direct', 'userIds': [c.id]});

  Future<ChatPreview> group(String title, List<Contact> people) => _create({'kind': 'group', 'title': title, 'userIds': [for (final c in people) c.id]});

  Future<ChatPreview> _create(Json body) async {
    final id = (await call('POST', '/chats', body: body) as Json)['id'] as String;
    if (byId(id) == null) await reload();
    return byId(id) ?? (throw const ApiError(0, 'Чат создан, но пока не открылся. Попробуйте ещё раз.'));
  }

  Future<List<(ChatPreview, Msg)>> search(String q) async {
    if (q.length < 2) return const [];
    final rows = await call('GET', '/search', query: {'q': q}) as List;
    return [
      for (final r in rows.cast<Json>())
        if (byId(r['chat_id'] as String) case final c?)
          (
            c,
            Msg(_preview(r), shortTime(DateTime.parse(r['created_at'] as String)),
                id: r['id'] as String, author: r['sender_id'] == myId ? null : r['sender_name'] as String),
          ),
    ];
  }
}

String clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _months = ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'];

/// Календарных дней от [t] до сегодня; через UTC, чтобы перевод часов не съел день.
int _daysAgo(DateTime t) {
  final n = DateTime.now();
  return DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
}

/// Плашка дня в переписке: «Сегодня», «Вчера», «12 декабря», в прошлых годах — с годом.
String dayLabel(DateTime utc) {
  final t = utc.toLocal();
  return switch (_daysAgo(t)) {
    <= 0 => 'Сегодня',
    1 => 'Вчера',
    _ => '${t.day} ${_months[t.month - 1]}${t.year == DateTime.now().year ? '' : ' ${t.year}'}',
  };
}

/// Время в списке чатов: сегодня — часы, вчера — «Вчера», на неделе — день, раньше — дата.
String shortTime(DateTime utc) {
  final t = utc.toLocal(), d = _daysAgo(t);
  String two(int n) => n.toString().padLeft(2, '0');
  return switch (d) {
    <= 0 => clock(t),
    1 => 'Вчера',
    < 7 => const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'][t.weekday - 1],
    _ => '${two(t.day)}.${two(t.month)}.${two(t.year % 100)}',
  };
}

/// «Был(а)…» по полю seen: online, recently, дата или ничего.
String seenText(String? seen) {
  final t = DateTime.tryParse(seen ?? '')?.toLocal();
  if (t == null) return seen == 'online' ? 'в сети' : seen == 'recently' ? 'был(а) недавно' : 'был(а) давно';
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return 'был(а) только что';
  if (m < 60) return 'был(а) ${plural(m, 'минуту', 'минуты', 'минут')} назад';
  return switch (_daysAgo(t)) {
    <= 0 => 'был(а) в ${clock(t)}',
    1 => 'был(а) вчера в ${clock(t)}',
    _ => 'был(а) ${t.day} ${_months[t.month - 1]}',
  };
}

/// UUID v4 для nonce: случайный номер, по которому сервер узнаёт повтор того же сообщения.
String _uuid() {
  final r = math.Random.secure(), b = List.generate(16, (_) => r.nextInt(256));
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
