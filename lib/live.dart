import 'dart:async';
import 'dart:convert';
import 'dart:io' show FileSystemException;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'attach.dart';
import 'contacts.dart';
import 'conversation.dart';
import 'home.dart';
import 'keys.dart';
import 'media.dart';
import 'prefs.dart';
import 'secure.dart';
import 'store.dart';
import 'voice.dart';

/// Настоящие чаты: вход, список и сообщения с сервера. [i] — null, пока человек не вошёл (или выбрал «Без входа»):
/// тогда экраны показывают демо-данные.
/// Известное хранится в базе на устройстве ([Store]): чаты открываются без сети, неотправленное переживает перезапуск.
class Live extends ChangeNotifier {
  Live._(this.me, this._store);

  static Live? i;

  /// Сеанс отозван или истёк: приложение возвращается ко входу.
  static VoidCallback? onExpired;

  static const _accountKey = 'account', _tokenKey = 'token';
  static const _secure = FlutterSecureStorage();
  static final _prefs = SharedPreferencesAsync();

  final Json me;

  /// null — базы нет: веб или сбой диска. Тогда всё только в памяти.
  final Store? _store;
  String get myId => me['id'] as String;

  /// Ключи шифрования. ponytail: в вебе их пока нет — там нужен неизвлекаемый ключ WebCrypto.
  late final keys = Keys(myId, call)..addListener(_onKeys);

  // ——— Шифрование ———

  /// Открытые зашифрованные чаты; null — ключей на устройстве нет (или ещё нет).
  Secure? _crypt;
  Future<Secure?>? _opening;

  /// null — зашифрованное здесь не прочитать: это веб, нет базы или не введён код. Нет связи — [ApiError].
  Future<Secure?> _safe() async {
    final store = _store;
    if (_crypt != null) return _crypt;
    if (kIsWeb || store == null || _stopped) return null;
    if (keys.state == KeyState.unknown) await keys.sync();
    final device = await keys.device;
    if (device == null || _stopped) return null;
    return _opening ??= () async {
      try {
        final s = await Secure.open(me: myId, keys: device, store: store, ask: call);
        if (_stopped) {
          await s.close();
          return null;
        }
        return _crypt = s;
      } on ApiError {
        rethrow;
      } catch (_) {
        throw const ApiError(500, 'Не получилось открыть зашифрованные чаты. Перезапустите Galinka.');
      } finally {
        _opening = null;
      }
    }();
  }

  KeyState _keysWere = KeyState.unknown;

  /// Ключи готовы — устройство сразу сообщает, что умеет читать зашифрованное; после ввода кода чаты перечитываются.
  void _onKeys() {
    notifyListeners();
    final was = _keysWere;
    _keysWere = keys.state;
    if (was == keys.state || keys.state != KeyState.ready) return;
    _safe().then((s) {
      if (s == null || _stopped || was != KeyState.locked) return;
      _events.add({'type': 'connected'});
      refresh();
    }).catchError((_) {}); // повторится, когда дойдёт до зашифрованного чата
  }

  Json? _row(String chat) => _rows.where((r) => r['id'] == chat).firstOrNull;

  /// Чат зашифрован. Своя отметка важнее слов сервера.
  bool isSecure(String? chat) => chat != null && (_row(chat)?['encrypted'] == true || (_store?.secureChats.contains(chat) ?? false));

  /// Есть зашифрованные чаты, а код восстановления не введён или не сохранён.
  bool get wantsCode =>
      (keys.state == KeyState.locked || keys.state == KeyState.ready && !keys.saved) && (_rows.any((r) => r['encrypted'] == true) || (_store?.secureChats.isNotEmpty ?? false));

  /// Сообщение с расшифрованным текстом — или с объяснением, почему его нет.
  Future<Json> _open(Secure? s, Json m, {required String chat, String? instead}) async {
    if (m['secure'] != true) return m;
    final r = s == null ? {...m, 'locked': true} : await s.read(m, chat: chat);
    if (r['locked'] != true) return r;
    return r
      ..remove('sealed')
      ..['body'] = instead ??
          (kIsWeb
              ? 'Зашифрованное сообщение. Откройте его в приложении на телефоне'
              : s == null
                  ? 'Зашифрованное сообщение. Введите код восстановления, чтобы прочитать'
                  : 'Это сообщение на вашем устройстве не прочитать');
  }

  Future<List<Json>> _openAll(String chat, List<Json> rows, {bool sync = false}) async {
    if (!rows.any((m) => m['secure'] == true)) return rows;
    final s = await _safe().catchError((_) => null);
    if (sync) await s?.sync(chat).catchError((_) {});
    return [for (final m in rows) await _open(s, m, chat: chat)];
  }

  /// Список чатов с сервера, какой он есть: последние сообщения в нём ещё закрыты.
  List<Json> _rows = const [];

  Future<void> _show() async {
    final rows = _rows;
    final s = rows.any((r) => r['encrypted'] == true) ? await _safe().catchError((_) => null) : null;
    final open = [
      for (final r in rows)
        if (r['encrypted'] != true)
          r
        else
          {
            ...r,
            for (final k in ['last_message', 'pinned_message'])
              if (r[k] case final Json m) k: await _open(s, m, chat: r['id'] as String, instead: 'Новое сообщение'),
          },
    ];
    if (_stopped || !identical(rows, _rows)) return; // пришёл список свежее
    for (final r in rows) {
      if (r['encrypted'] == true && _store?.secureChats.contains(r['id']) == false) _store?.setCursor(r['id'] as String, 0);
    }
    _store?.saveChats(open);
    chats = [for (final r in open) _chat(r)];
    loaded = true;
    notifyListeners();
  }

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
    await i?._stop(); // прежняя база закрывается до того, как на её месте появится новая
    _start(account, await Store.open(fresh: true));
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
      final store = await Store.open(), live = _start(jsonDecode(account) as Json, store);
      if (store != null) await live._recall(store);
      return true;
    } catch (_) {
      return false; // хранилище недоступно — человек войдёт заново
    }
  }

  static Live _start(Json account, Store? store) {
    i?._stop();
    final live = i = Live._(account, store);
    live._showMe(account);
    unawaited(live._listen());
    return live;
  }

  /// Прошлый сеанс из базы: список чатов и то, что не успело уйти.
  Future<void> _recall(Store store) async {
    if (store.chats case final rows?) {
      for (final r in rows) {
        // Кто был в сети тогда, неизвестно где сейчас.
        if (r['peer'] case {'seen': 'online'}) (r['peer'] as Json)['seen'] = 'recently';
      }
      _rows = rows;
      chats = [for (final r in rows) _chat(r)];
      loaded = true;
    }
    for (final (:nonce, :chat, :data) in store.held) {
      try {
        final files = [
          for (final (n, f) in (data['files'] as List).cast<Json>().indexed)
            Outgoing(f['name'] as String, f['type'] as String, await store.file(nonce, n).readAsBytes(), asFile: f['asFile'] == true)
              ..uploadId = f['uploadId'] as String?
              ..kept = true,
        ];
        final reply = data['reply'] as Json?, at = DateTime.parse(data['at'] as String).toLocal(), wave = data['wave'] as List?, one = files.firstOrNull;
        if (files.isNotEmpty) {
          _files[nonce] = files;
          progress[nonce] = ValueNotifier(0);
        }
        (outbox[chat] ??= []).add(Msg(
          data['text'] as String,
          clock(at),
          at: at,
          nonce: nonce,
          state: data['failed'] == true ? Sent.failed : Sent.sending,
          reply: reply == null ? null : Msg(reply['text'] as String, '', id: reply['id'] as String?, author: reply['author'] as String?, senderId: reply['from'] as String?),
          forwardFrom: data['fwd'] as String?,
          wave: wave == null ? null : [for (final v in wave) (v as num).toDouble()],
          seconds: data['seconds'] as int? ?? 0,
          audio: wave == null ? null : store.file(nonce, 0).path,
          photos: one == null || one.asFile || wave != null ? null : [for (final f in files) f.bytes],
          file: one != null && one.asFile ? (name: one.name, size: formatSize(one.bytes.length)) : null,
        ));
      } on FileSystemException {
        unawaited(store.release(nonce, (data['files'] as List).length)); // вложение пропало — отправлять нечего
      }
    }
    store.sweep();
    _flush(); // связь могла появиться, пока читали диск
  }

  /// Запомнить неотправленное. Сообщение с вложениями — только когда все они уже на диске.
  void _keep(String chat, Msg m) {
    final files = _files[m.nonce] ?? const <Outgoing>[];
    if (files.any((f) => !f.kept)) return;
    _store?.hold(m.nonce!, chat, {
      'text': m.text,
      'at': m.at!.toUtc().toIso8601String(),
      'failed': m.state == Sent.failed,
      if (m.reply case final r?) 'reply': {'id': r.id, 'text': r.preview, 'author': r.author, 'from': r.senderId},
      'fwd': ?m.forwardFrom,
      if (m.wave != null) ...{'wave': m.wave, 'seconds': m.seconds},
      'files': [for (final f in files) {'name': f.name, 'type': f.type, 'asFile': f.asFile, 'uploadId': f.uploadId}],
    });
  }

  Future<void> _keepFiles(String chat, String nonce, List<Outgoing> files) async {
    final store = _store;
    if (store == null) return;
    try {
      for (final (n, f) in files.indexed) {
        await store.file(nonce, n).writeAsBytes(f.bytes, flush: true);
      }
    } on FileSystemException {
      return; // нет места: сообщение уйдёт, если приложение не закроют
    }
    final m = outbox[chat]?.where((x) => x.nonce == nonce).firstOrNull;
    if (m == null) return store.release(nonce, files.length); // ушло или отменено раньше, чем записалось
    for (final f in files) {
      f.kept = true;
    }
    _keep(chat, m);
  }

  /// Есть ли то, что ещё не ушло: при выходе оно пропадёт.
  bool get unsent => outbox.values.any((box) => box.isNotEmpty);

  static Future<void> signOut() async {
    final live = i;
    if (live == null) return;
    i = null;
    if (live._stop() case final closing?) await closing;
    live._store?.wipe();
    // Сначала отзываем токен на сервере; без сети он просто истечёт через 30 дней.
    await Api.call('POST', '/auth/logout', body: const {}).then((_) {}, onError: (_) {});
    await _forget();
  }

  static Future<void> _forget() async {
    Api.token = null;
    for (final k in ['me_name', 'me_login', 'me_about']) {
      Prefs.i.set(k, '');
    }
    unawaited(Media.clear()); // выход не ждёт диска
    await _prefs.remove(_accountKey).catchError((_) {});
    if (kIsWeb) return;
    for (final forget in [() => _secure.delete(key: _tokenKey), Keys.forget, Store.forgetKey]) {
      await forget().catchError((_) {});
    }
  }

  void _expired() {
    if (i != this) return;
    i = null;
    final closing = _stop();
    closing == null ? _store?.wipe() : unawaited(closing.then((_) => _store?.wipe()));
    unawaited(_forget());
    onExpired?.call();
  }

  bool _stopped = false;
  StreamSubscription<Json>? _sub;

  /// null — ждать нечего; иначе файлы можно стирать, когда закроется база групп.
  Future<void>? _stop() {
    _stopped = true;
    // Отмена недооткрытого потока возвращает его ошибку сюда; она уже никому не нужна.
    _sub?.cancel().then((_) {}, onError: (_) {});
    _again?.cancel();
    for (final t in _typingOff.values) {
      t.cancel();
    }
    _events.close();
    keys.dispose();
    final closing = _crypt?.close().timeout(const Duration(seconds: 2), onTimeout: () {}).catchError((_) {});
    _store?.close();
    return closing;
  }

  /// Карточка профиля в настройках читает имя, логин и «о себе» отсюда.
  void _showMe(Json a) {
    Prefs.i
      ..set('me_name', a['name'] as String? ?? '')
      ..set('me_login', a['username'] as String? ?? '')
      ..set('me_about', a['bio'] as String? ?? Prefs.i.get<String>('me_about'));
  }

  Future<void> saveMe(Json fields) async => _updateMe(await call('PATCH', '/me', body: fields) as Json);

  /// Своя аватарка; null — убрать.
  Future<void> setAvatar(Uint8List? photo) async => _updateMe(
      await (photo == null ? call('DELETE', '/me/avatar') : _guard(() => Api.form('/me/avatar', photo, 'avatar.png'))) as Json);

  Future<void> _updateMe(Json a) async {
    if (_stopped) return;
    me.addAll(a);
    _showMe(me);
    notifyListeners();
    await _prefs.setString(_accountKey, jsonEncode(me));
  }

  /// Запрос от имени вошедшего: отозванный сеанс возвращает ко входу.
  Future<dynamic> call(String method, String path, {Map<String, String>? query, Object? body, Duration wait = const Duration(seconds: 20)}) =>
      _guard(() => Api.call(method, path, query: query, body: body, wait: wait));

  Future<dynamic> _guard(Future<dynamic> Function() ask) async {
    try {
      return await ask();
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

  final _lanes = <String, Future<void>>{};

  /// Зашифрованное сообщение сначала расшифровывается, и всё, что пришло в этот чат следом, ждёт его: порядок событий важен.
  void _onEvent(Json e) {
    final chat = e['chatId'] as String?, secret = (e['message'] as Json?)?['secure'] == true, before = _lanes[chat];
    if (chat == null || e['type'] == 'typing' || before == null && !secret) return _handle(e);
    late final Future<void> lane;
    lane = (before ?? Future<void>.value()).then((_) async {
      final ready = secret ? {...e, 'message': (await _openAll(chat, [e['message'] as Json], sync: true)).single} : e;
      if (_lanes[chat] == lane) _lanes.remove(chat);
      if (!_stopped) _handle(ready);
    });
    _lanes[chat] = lane;
  }

  void _handle(Json e) {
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
        _fresh.clear();
        _flush();
        if (!kIsWeb) keys.sync().catchError((_) {}); // не вышло — повторим при следующем подключении
        // Имя или фото могли сменить на другом устройстве.
        call('GET', '/me').then((a) => _updateMe(a as Json)).catchError((_) {});
      case 'message' when chat != null:
        _stopTyping(chat);
        _store == null ? null : _learn(_store, chat, e['message'] as Json);
      case 'read' when chat != null && e['userId'] != myId:
        _store?.readTo(chat, e['lastMessageId'] as String? ?? '');
      case 'refresh' when e['deletedId'] != null:
        _store?.delete(e['deletedId'] as String);
    }
    _events.add(e);
    refresh();
  }

  // ——— База ———

  /// Чаты, чья переписка в базе доходит до последнего сообщения, — со времени последнего подключения.
  final _fresh = <String>{};

  /// Чаты, где пришло новое, а прежнее ещё не догнали: сохранить одно новое значило бы оставить дыру.
  final _behind = <String>{};

  void _learn(Store store, String chat, Json m) {
    if (store.has(m['id'] as String)) {
      store.put(chat, m);
    } else if (!_fresh.contains(chat)) {
      _behind.add(chat);
    } else if ((m['created_at'] as String).compareTo(store.newest(chat)) >= 0) {
      store.put(chat, m); // правка старого, чего в базе нет, туда и не попадает
    }
  }

  bool _catching = false, _catchAgain = false;

  /// Догнать чаты, где без нас появилось новое: их последняя страница ложится в базу, и чат откроется без сети.
  Future<void> _catchUp() async {
    final store = _store;
    if (store == null) return;
    _catchAgain = true;
    if (_catching) return;
    _catching = true;
    try {
      while (_catchAgain) {
        _catchAgain = false;
        // ponytail: 50 свежих чатов; остальные попадут в базу, когда их откроют.
        for (final ChatPreview(:id!, :lastId) in chats.take(50)) {
          if (_stopped || offline) return;
          if (_behind.contains(id) || lastId != null && !store.has(lastId)) {
            await history(id);
          } else {
            if (lastId == null) store.page(id, const [], more: false);
            _fresh.add(id);
          }
        }
      }
      // Последние сообщения зашифрованных чатов теперь можно показать в списке.
      if (_rows.any((r) => r['encrypted'] == true)) await _show();
    } on ApiError {
      // Продолжим со следующим событием или подключением.
    } finally {
      _catching = false;
    }
  }

  /// Переписка из базы — чтобы чат открылся сразу, не дожидаясь сервера.
  List<Msg> saved(String chat) => [for (final m in _store?.messages(chat) ?? const <Json>[]) message(m)];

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
    _rows = rows.cast<Json>();
    await _show();
    if (!_stopped) unawaited(_catchUp());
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
      avatar: (c['avatar'] ?? peer?['avatar']) as String?,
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
        avatar: u['avatar'] as String?,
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
    final body = m['body'] as String? ?? '', poll = m['poll'] as Json?, media = _media(file);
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
      album: m['album_id'] as String?,
      photos: media.photos,
      file: media.file,
      remote: media.remote,
      wave: media.wave,
      seconds: media.seconds,
      reactions: [
        for (final r in (m['reactions'] as List? ?? const []).cast<Json>()) (emoji: r['emoji'] as String, count: r['count'] as int, mine: r['mine'] == true),
      ],
    );
  }

  /// Вложение: снимок, голосовое или файл. Видео и кружки пока показываются файлом.
  static ({List<Object>? photos, FileInfo? file, RemoteFile? remote, List<double>? wave, int seconds}) _media(Json? f) {
    if (f == null) return (photos: null, file: null, remote: null, wave: null, seconds: 0);
    final id = f['id'] as String, name = f['name'] as String, mime = f['mime'] as String? ?? '', size = f['size'] as int? ?? 0;
    final remote = (id: id, name: name, size: size), shown = f['as_file'] != true;
    if (shown && mime.startsWith('image/')) {
      final thumb = f['thumb'] as String?;
      final small = thumb == null ? null : base64Decode(thumb.substring(thumb.indexOf(',') + 1));
      return (photos: [RemotePhoto(id, name: name, thumb: small)], file: null, remote: remote, wave: null, seconds: 0);
    }
    if (shown && mime.startsWith('audio/') && name.startsWith('Голосовое-')) {
      // Громкость сервер отдаёт числами 0…31. Длины не отдаёт: считаем по размеру (64 кбит/с), точную скажет проигрыватель.
      final bars = [for (final v in f['waveform'] as List? ?? const []) (v as num) / 31];
      return (photos: null, file: null, remote: remote, wave: bars.isEmpty ? List.filled(36, .2) : compressWave(bars), seconds: math.max(1, (size / 8000).round()));
    }
    return (photos: null, file: (name: name, size: formatSize(size)), remote: remote, wave: null, seconds: 0);
  }

  /// Вложения чата для профиля, новые сверху: `media`, `file` или `voice`.
  /// ponytail: последние 60; листание по `cursor` — когда кому-то понадобится дальше.
  Future<List<Msg>> attachments(String chat, String type) async {
    final r = await call('GET', '/chats/$chat/media', query: {'type': type}) as Json;
    return [
      for (final x in (r['items'] as List).cast<Json>())
        if (_media(x['file'] as Json?) case final a) Msg('', '', id: x['id'] as String, photos: a.photos, file: a.file, remote: a.remote, wave: a.wave, seconds: a.seconds),
    ];
  }

  /// Страница истории, старые сверху. [before] — всё, что раньше этого сообщения; [through] — всё от него до конца.
  /// Без связи — то, что есть в базе.
  Future<({List<Msg> msgs, bool more})> history(String chat, {String? before, String? through, String? q}) async {
    ({List<Msg> msgs, bool more})? known() {
      final rows = q != null ? _store?.search(q, chat: chat).reversed : _store?.messages(chat, before: before, through: through);
      return rows == null || rows.isEmpty ? null : (msgs: [for (final m in rows) message(m)], more: q == null);
    }

    if (offline) {
      if (known() case final k?) return k;
    }
    final last = before == null && q == null;
    if (last) _behind.remove(chat);
    final dynamic r;
    try {
      r = await call('GET', '/chats/$chat/messages', query: {'before': ?before, 'through': ?through, 'q': ?q});
    } on ApiError catch (e) {
      if (e.status == 0) {
        if (known() case final k?) return k;
      }
      rethrow;
    }
    var rows = ((r is Map ? r['messages'] : r) as List).cast<Json>();
    final more = r is Map ? r['hasOlder'] == true : rows.length >= 60;
    rows = await _openAll(chat, rows, sync: last);
    // Зашифрованное сервер не найдёт: ищем и в том, что есть на устройстве.
    if (q != null && isSecure(chat)) rows = _both(rows, _store?.search(q, chat: chat) ?? const []).reversed.toList();
    if (q == null && !_stopped) _store?.page(chat, rows, more: more, before: before);
    if (last && !_behind.contains(chat)) _fresh.add(chat);
    return (msgs: [for (final m in rows) message(m)], more: more);
  }

  /// Ещё не ушедшее, по чатам: переживает закрытие экрана чата.
  final outbox = <String, List<Msg>>{};
  final _sending = <String>{};

  /// Что приложено к неотправленному и какая доля уже ушла — по nonce.
  final _files = <String, List<Outgoing>>{};
  final progress = <String, ValueNotifier<double>>{};

  Msg send(String chat, String text, {Msg? reply}) => post(chat, Msg(text, '', reply: reply));

  /// Отправить сообщение, с вложениями или без: оно сразу встаёт в ленту и уходит само.
  Msg post(String chat, Msg draft, [List<Outgoing> files = const []]) {
    final at = DateTime.now(), nonce = _uuid();
    final m = draft.copyWith(time: clock(at), at: at, nonce: nonce, state: Sent.sending);
    if (files.isNotEmpty) {
      _files[nonce] = files;
      progress[nonce] = ValueNotifier(0);
    }
    (outbox[chat] ??= []).add(m);
    files.isEmpty ? _keep(chat, m) : unawaited(_keepFiles(chat, nonce, files));
    unawaited(_drain(chat, files: files.isNotEmpty));
    return m;
  }

  /// Повторить то, что не ушло.
  void retry(String chat, Msg m) {
    final box = outbox[chat], i = box?.indexWhere((x) => x.nonce == m.nonce) ?? -1;
    if (i < 0) return;
    _keep(chat, box![i] = box[i].copyWith(state: Sent.sending));
    _events.add({'type': 'sending', 'chatId': chat, 'nonce': m.nonce});
    unawaited(_drain(chat, files: _files.containsKey(m.nonce)));
  }

  void drop(String chat, Msg m) {
    outbox[chat]?.removeWhere((x) => x.nonce == m.nonce);
    final files = _files.remove(m.nonce);
    progress.remove(m.nonce);
    unawaited(_store?.release(m.nonce!, files?.length ?? 0));
  }

  /// Остановить загрузку и убрать сообщение.
  void cancel(String nonce) {
    for (final MapEntry(key: chat, value: box) in outbox.entries) {
      final m = box.where((x) => x.nonce == nonce).firstOrNull;
      if (m == null) continue;
      for (final f in _files[nonce] ?? const <Outgoing>[]) {
        if (f.uploadId != null && f.fileId == null) call('DELETE', '/uploads/${f.uploadId}').catchError((_) {});
      }
      drop(chat, m);
      _events.add({'type': 'dropped', 'chatId': chat, 'nonce': nonce});
      return;
    }
  }

  void _flush() {
    for (final chat in [...outbox.keys]) {
      _drain(chat);
      _drain(chat, files: true);
    }
  }

  /// Загрузить то, что ещё не загружено; вернуть номера файлов. null — отправку тем временем отменили.
  Future<List<String>?> _upload(String chat, String nonce) async {
    final files = _files[nonce];
    if (files == null) return null;
    final total = files.fold(0, (n, f) => n + f.bytes.length);
    var before = 0;
    for (final f in files) {
      final size = f.bytes.length, part = size <= 4 * 1024 * 1024 ? 256 * 1024 : 2 * 1024 * 1024;
      while (f.fileId == null) {
        if (_stopped || _files[nonce] == null) return null;
        try {
          var at = 0;
          if (f.uploadId == null) {
            final meta = f.type.startsWith('image/') && !f.asFile ? await photoMeta(f.bytes) : null;
            f.uploadId = (await call('POST', '/chats/$chat/uploads', body: {'name': f.name, 'type': f.type, 'size': size, ...?meta}) as Json)['id'] as String;
            if (outbox[chat]?.where((x) => x.nonce == nonce).firstOrNull case final m?) _keep(chat, m); // после перезапуска загрузка продолжится
          } else {
            final had = await call('GET', '/uploads/${f.uploadId}') as Json;
            at = had['offset'] as int;
            if (had['file'] != null) f.fileId = f.uploadId;
          }
          while (at < size && f.fileId == null) {
            if (_stopped || _files[nonce] == null) return null;
            final chunk = Uint8List.sublistView(f.bytes, at, math.min(size, at + part));
            at = (await call('PUT', '/uploads/${f.uploadId}', query: {'offset': '$at'}, body: chunk, wait: const Duration(seconds: 60)) as Json)['offset'] as int;
            progress[nonce]?.value = (before + at) / total;
          }
          if (f.fileId == null) {
            final done = await call('POST', '/uploads/${f.uploadId}/finish', query: {if (f.asFile) 'asFile': '1'}, body: const {}, wait: const Duration(seconds: 90)) as Json;
            f.fileId = done['id'] as String;
          }
        } on ApiError catch (e) {
          // 409 — часть уже дошла, хотя ответ потерялся: спросим, докуда. 404 — начатое устарело: начнём заново.
          if (e.status == 404 && f.uploadId != null) {
            f.uploadId = null;
          } else if (e.status != 409) {
            rethrow;
          }
        }
      }
      if (f.type.startsWith('image/') && !f.asFile) Media.sent(f.fileId!, f.bytes);
      before += size;
    }
    return [for (final f in files) f.fileId!];
  }

  /// Сообщения чата уходят по одному, в порядке написания. Повтор безопасен: сервер узнаёт сообщение по nonce.
  /// Вложения идут своей очередью: большой файл не держит текст, написанный после него.
  Future<void> _drain(String chat, {bool files = false}) async {
    final lane = files ? '$chat/files' : chat;
    if (!_sending.add(lane)) return;
    try {
      while (!_stopped) {
        final m = outbox[chat]?.where((x) => x.state == Sent.sending && _files.containsKey(x.nonce) == files).firstOrNull;
        if (m == null) return;
        try {
          final ids = files ? await _upload(chat, m.nonce!) : null;
          if (files && ids == null) continue;
          final r = await _deliver(chat, m, {'fileIds': ?ids, if (ids != null && ids.length > 1) 'album': true});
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
          if (i < 0) continue; // отменили, пока шёл запрос
          _keep(chat, box[i] = box[i].copyWith(state: Sent.failed));
          // Загруженное, но не отправленное сервер со временем убирает: повтор загрузит заново.
          if (e.status == 404) {
            for (final f in _files[m.nonce] ?? const <Outgoing>[]) {
              f.uploadId = f.fileId = null;
            }
          }
          _events.add({'type': 'failed', 'chatId': chat, 'nonce': m.nonce, 'error': e.message});
        }
      }
    } finally {
      _sending.remove(lane);
    }
  }

  Future<Json> _deliver(String chat, Msg m, Json files) async {
    // Чат шифруется с первого сообщения после того, как у всех в нём появилась новая Galinka.
    if (!isSecure(chat) && _row(chat)?['encryptable'] == true) {
      if (await _safe() case final s?) {
        await s.enable(chat);
        _store!.setCursor(chat, _store.cursor(chat));
      }
    }
    if (isSecure(chat)) {
      final s = await _safe(), reply = m.reply;
      if (s == null) {
        throw const ApiError(403, kIsWeb ? 'Этот чат зашифрован. Пишите в него из приложения на телефоне.' : 'Чтобы писать в этот чат, введите код восстановления в настройках.');
      }
      return s.send(chat, m.nonce!, body: m.text, fwd: m.forwardFrom, extra: files,
          reply: reply?.id == null
              ? null
              : {
                  'id': reply!.id!,
                  'from': reply.senderId ?? (reply.author == null ? myId : ''),
                  'name': reply.author ?? me['name'] as String,
                  'text': reply.preview.characters.take(200).string,
                });
    }
    try {
      return await call('POST', '/chats/$chat/messages',
          body: {'body': m.text, 'nonce': m.nonce, 'replyTo': ?m.reply?.id, 'forwardedFrom': ?m.forwardFrom, ...files}) as Json;
    } on ApiError catch (e) {
      if (e.status != 409) rethrow;
      await reload(); // чат могли зашифровать только что
      if (!isSecure(chat)) rethrow;
      return _deliver(chat, m, files);
    }
  }

  Secure _ready() => _crypt ?? (throw const ApiError(403, 'Чтобы менять сообщения в этом чате, введите код восстановления в настройках.'));

  Future<void> edit(String chat, Msg m, String text) async {
    if (_store?.secret(m.id!) != null) return _ready().edit(chat, m.id!, text);
    if (isSecure(chat)) throw const ApiError(409, 'Это сообщение написано до шифрования чата, его уже не изменить.');
    await call('PATCH', '/chats/$chat/messages/${m.id}', body: {'body': text});
  }

  /// Поставить или снять свою реакцию; в Galinka она одна, поэтому прежняя снимается.
  Future<void> react(String chat, Msg m, String emoji) async {
    final mine = m.reactions.where((r) => r.mine);
    if (_store?.secret(m.id!) != null) return _ready().react(chat, m.id!, mine.any((r) => r.emoji == emoji) ? '' : emoji);
    for (final e in [for (final r in mine) if (r.emoji != emoji) r.emoji, emoji]) {
      await call('POST', '/chats/$chat/messages/${m.id}/reactions', body: {'emoji': e});
    }
  }

  /// Переслать. Обычное копирует сервер; зашифрованное он не прочитает, поэтому приложение отправляет заново. Вернёт отправленное им самим.
  Future<List<Msg>> forward(ChatPreview to, List<Msg> ms) async {
    if (!isSecure(to.id) && !ms.any((m) => _store?.secret(m.id!) != null)) {
      await call('POST', '/chats/${to.id}/forward', body: {'messageIds': [for (final m in ms) m.id]});
      return const [];
    }
    // ponytail: вложения — вместе с шифрованием файлов, четвёртый шаг docs/encryption.md.
    if (ms.any((m) => m.remote != null || m.text.isEmpty)) throw const ApiError(400, 'Фото и файлы в зашифрованный чат и из него пока не переслать.');
    return [for (final m in ms) post(to.id!, Msg(m.text, '', forwardFrom: m.forwardFrom ?? m.author ?? me['name'] as String))];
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

  /// Находки сервера и базы вместе, новые сверху.
  static List<Json> _both(List<Json> server, List<Json> local) =>
      [...{for (final m in [...server, ...local]) m['id']: m}.values]..sort((a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String));

  Future<List<(ChatPreview, Msg)>> search(String q) async {
    if (q.length < 2) return const [];
    final List<Json> rows;
    try {
      rows = (await call('GET', '/search', query: {'q': q}) as List).cast();
    } on ApiError catch (e) {
      if (e.status != 0 || _store == null) rethrow;
      // Без связи ищем по базе.
      return [
        for (final m in _store.search(q))
          if (byId(m['chat_id'] as String) case final c?) (c, message(m).copyWith(time: shortTime(DateTime.parse(m['created_at'] as String)))),
      ];
    }
    // ponytail: в зашифрованных чатах находится то, что уже есть на устройстве; на новом телефоне это пока последние страницы.
    final secret = [for (final m in _store?.search(q) ?? const <Json>[]) if (m['secure'] == true) {...m, 'sender_name': (m['sender'] as Json?)?['name'] ?? ''}];
    return [
      for (final r in _both(rows, secret))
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
