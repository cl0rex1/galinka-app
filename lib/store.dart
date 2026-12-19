import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart' show SecretKeyData;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';

import 'search.dart' show fold;
import 'store_web.dart' if (dart.library.io) 'store_io.dart';

typedef Held = ({String nonce, String chat, Map<String, dynamic> data});

/// База на устройстве: список чатов, переписка и неотправленное. Сообщения лежат такими, какими их прислал сервер.
/// История каждого чата сплошная — от самого старого известного сообщения до последнего, без дыр.
/// Файл базы зашифрован, ключ лежит в защищённом хранилище системы (на Android — Keystore).
/// Вложения неотправленных лежат рядом, каждое под своим ключом из базы.
/// Сбой базы приложению не мешает: читать нечего, запись пропускается.
class Store {
  Store._(this._db, this._files);

  final CommonDatabase _db;

  /// Вложения неотправленных сообщений.
  final Directory _files;

  /// Где лежит база; null — в папке приложения. Подменяют тесты.
  static Directory? home;

  static const _keyName = 'db', _secure = FlutterSecureStorage();

  static Future<String> _key({required bool fresh}) async {
    if (!fresh) {
      if (await _secure.read(key: _keyName) case final key?) return key;
    }
    final key = [for (final b in SecretKeyData.random(length: 32).bytes) b.toRadixString(16).padLeft(2, '0')].join();
    await _secure.write(key: _keyName, value: key);
    return key;
  }

  /// Без ключа от базы, даже недостёртой, толку нет.
  static Future<void> forgetKey() => _secure.delete(key: _keyName);

  /// [fresh] — начать с чистой базы: вошёл человек, прежнее могло остаться от другого.
  static Future<Store?> open({bool fresh = false}) async {
    if (kIsWeb) return null;
    try {
      final dir = Directory('${(home ?? await getApplicationSupportDirectory()).path}/store');
      if (fresh && dir.existsSync()) dir.deleteSync(recursive: true);
      final key = await _key(fresh: fresh);
      try {
        return _open(dir, key);
      } on SqliteException {
        // Файл базы испорчен или ключ к нему пропал: всё, кроме неотправленного, сервер отдаст заново.
        dir.deleteSync(recursive: true);
        return _open(dir, key);
      }
    } catch (_) {
      return null;
    }
  }

  static Store _open(Directory dir, String key) {
    dir.createSync(recursive: true);
    final db = openDb('${dir.path}/galinka.db', key)!;
    try {
      db.execute('''
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        PRAGMA secure_delete = ON;
        CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS messages(id TEXT PRIMARY KEY, chat TEXT NOT NULL, at TEXT NOT NULL, n INTEGER NOT NULL, expires TEXT, text TEXT NOT NULL, json TEXT NOT NULL);
        CREATE INDEX IF NOT EXISTS messages_chat ON messages(chat, at, n);
        CREATE INDEX IF NOT EXISTS messages_n ON messages(n);
        CREATE TABLE IF NOT EXISTS outbox(n INTEGER PRIMARY KEY, nonce TEXT NOT NULL UNIQUE, chat TEXT NOT NULL, json TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS secure(chat TEXT PRIMARY KEY, n INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS secrets(id TEXT PRIMARY KEY, chat TEXT NOT NULL, n INTEGER NOT NULL, kept INTEGER NOT NULL, json TEXT NOT NULL);
        CREATE INDEX IF NOT EXISTS secrets_unkept ON secrets(n) WHERE kept = 0;
        CREATE TRIGGER IF NOT EXISTS secrets_gone AFTER DELETE ON messages BEGIN DELETE FROM secrets WHERE id = OLD.id AND kept = 1; END;
        PRAGMA user_version = 2;
      ''');
      db.execute('DELETE FROM messages WHERE expires <= ?', [_now]);
    } catch (_) {
      db.close();
      rethrow;
    }
    return Store._(db, Directory('${dir.path}/outbox')..createSync());
  }

  static String get _now => DateTime.now().toUtc().toIso8601String();

  bool _closed = false;

  T _safe<T>(T otherwise, T Function() f) {
    if (_closed) return otherwise;
    try {
      return f();
    } on SqliteException {
      return otherwise;
    }
  }

  void _all(void Function() f) => _safe(null, () {
        _db.execute('BEGIN');
        try {
          f();
          _db.execute('COMMIT');
        } catch (_) {
          _db.execute('ROLLBACK');
          rethrow;
        }
      });

  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  /// Закрыть и стереть: после выхода переписки на устройстве не остаётся.
  void wipe() {
    close();
    try {
      _files.parent.deleteSync(recursive: true);
    } on FileSystemException {
      // Что не стёрлось сейчас, сотрёт следующий вход.
    }
  }

  // ——— Чаты ———

  List<Map<String, dynamic>>? get chats => _safe(null, () {
        final r = _db.select("SELECT v FROM kv WHERE k = 'chats'");
        return r.isEmpty ? null : (jsonDecode(r.first['v'] as String) as List).cast<Map<String, dynamic>>();
      });

  /// Список с сервера — полный: переписка пропавших из него чатов уходит и отсюда.
  void saveChats(List<dynamic> rows) => _all(() {
        _db.execute("INSERT OR REPLACE INTO kv VALUES('chats', ?)", [jsonEncode(rows)]);
        _db.execute('DELETE FROM messages WHERE chat NOT IN (SELECT value FROM json_each(?))', [jsonEncode([for (final r in rows) (r as Map)['id']])]);
        _db.execute('DELETE FROM secrets WHERE chat NOT IN (SELECT value FROM json_each(?))', [jsonEncode([for (final r in rows) (r as Map)['id']])]);
      });

  // ——— Зашифрованные чаты ———

  /// База групп openmls. Лежит рядом и стирается вместе с этой.
  String get groups => '${_files.parent.path}/groups.db';

  String? note(String k) => _safe(null, () => _db.select('SELECT v FROM kv WHERE k = ?', [k]).firstOrNull?['v'] as String?);

  void setNote(String k, String v) => _safe(null, () => _db.execute('INSERT OR REPLACE INTO kv VALUES(?, ?)', [k, v]));

  /// Чаты, о которых известно, что они зашифрованы. Отметка не снимается: сервер не уговорит писать туда открыто.
  Set<String> get secureChats => _safe(const {}, () => {for (final r in _db.select('SELECT chat FROM secure').rows) r[0]! as String});

  /// До какой записи чат прочитан.
  int cursor(String chat) => _safe(0, () => _db.select('SELECT n FROM secure WHERE chat = ?', [chat]).firstOrNull?['n'] as int? ?? 0);

  void setCursor(String chat, int n) => _safe(null, () => _db.execute('INSERT OR REPLACE INTO secure VALUES(?, ?)', [chat, n]));

  /// Содержание зашифрованного сообщения: второй раз его не расшифровать. [n] — до какой записи оно учтено.
  /// [kept] — закрытая копия уже на сервере. Вместе с такой записью уходит и содержание, когда сообщение удалено.
  void keep(String id, String chat, int n, Map<String, dynamic> data, {bool kept = false}) =>
      _safe(null, () => _db.execute('INSERT OR REPLACE INTO secrets VALUES(?, ?, ?, ?, ?)', [id, chat, n, kept ? 1 : 0, jsonEncode(data)]));

  ({int n, Map<String, dynamic> data})? secret(String id) => _safe(null, () {
        final r = _db.select('SELECT n, json FROM secrets WHERE id = ?', [id]).firstOrNull;
        return r == null ? null : (n: r['n'] as int, data: _json(r['json']));
      });

  List<({String id, int n, Map<String, dynamic> data})> get unkept => _safe(const [], () => [
        for (final r in _db.select('SELECT id, n, json FROM secrets WHERE kept = 0 ORDER BY n LIMIT 50')) (id: r['id'] as String, n: r['n'] as int, data: _json(r['json'])),
      ]);

  void setKept(String id, int n) => _safe(null, () => _db.execute('UPDATE secrets SET kept = 1 WHERE id = ? AND n = ?', [id, n]));

  // ——— Переписка ———

  bool has(String id) => _safe(false, () => _db.select('SELECT 1 FROM messages WHERE id = ?', [id]).isNotEmpty);

  /// Время последнего известного сообщения чата.
  String newest(String chat) => _safe('', () => _db.select('SELECT max(at) AS at FROM messages WHERE chat = ?', [chat]).first['at'] as String? ?? '');

  void put(String chat, Map<String, dynamic> m) => _safe(null, () => _put(chat, m, _edge('max') + 1));

  // Снимки альбома сервер создаёт в одну миллисекунду: их порядок держит [n], известному сообщению его меняет только [move].
  void _put(String chat, Map<String, dynamic> m, int n, {bool move = false}) => _db.execute('''
      INSERT INTO messages VALUES(?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET
        at = excluded.at, n = ${move ? 'excluded.n' : 'n'}, expires = excluded.expires, text = excluded.text, json = excluded.json''',
      [m['id'], chat, m['created_at'], n, m['expires_at'], fold(m['body'] as String? ?? ''), jsonEncode(m)]);

  int _edge(String end) => _db.select('SELECT $end(n) AS n FROM messages').first['n'] as int? ?? 0;

  void delete(String id) => _safe(null, () {
        _db.execute('DELETE FROM messages WHERE id = ?', [id]);
        _db.execute('DELETE FROM secrets WHERE id = ?', [id]);
      });

  /// Собеседник прочитал всё до сообщения [last].
  void readTo(String chat, String last) => _safe(
      null,
      () => _db.execute(
          r"UPDATE messages SET json = json_set(json, '$.read_by', 1) WHERE chat = ? AND at <= (SELECT at FROM messages WHERE id = ?) AND json_extract(json, '$.read_by') = 0",
          [chat, last]));

  /// Страница истории с сервера, старые сверху; [more] — есть и раньше. Без [before] она кончается последним сообщением чата.
  /// Чего в странице нет, то удалено. Если с известным она не смыкается, прежнее забываем: между ними дыра.
  void page(String chat, List<Map<String, dynamic>> rows, {required bool more, String? before}) {
    if (before != null && !has(before)) return;
    _all(() {
      final ids = jsonEncode([for (final m in rows) m['id']]);
      final meets = !more || before != null || _db.select('SELECT 1 FROM messages WHERE id IN (SELECT value FROM json_each(?)) LIMIT 1', [ids]).isNotEmpty;
      _db.execute('''
        DELETE FROM messages WHERE chat = ?1 AND id NOT IN (SELECT value FROM json_each(?2))
          AND (?3 IS NULL OR at > ?3) AND (?4 IS NULL OR at < (SELECT at FROM messages WHERE id = ?4))''',
          [chat, ids, if (meets && more) rows.firstOrNull?['created_at'] else null, before]);
      final from = before == null ? _edge('max') + 1 : _edge('min') - rows.length;
      for (final (i, m) in rows.indexed) {
        _put(chat, m, from + i, move: before == null);
      }
    });
  }

  /// Последние [limit] сообщений — или столько же до [before], или всё от [through] до конца. Старые сверху.
  List<Map<String, dynamic>> messages(String chat, {String? before, String? through, int limit = 60}) => _safe(const [], () {
        if (through != null && !has(through)) return const [];
        final r = _db.select('''
          SELECT json FROM messages WHERE chat = ?1 AND (expires IS NULL OR expires > ?2)
            AND (?3 IS NULL OR (at, n) < (SELECT at, n FROM messages WHERE id = ?3))
            AND (?4 IS NULL OR (at, n) >= (SELECT at, n FROM messages WHERE id = ?4))
          ORDER BY at DESC, n DESC LIMIT ?5''', [chat, _now, before, through, through == null ? limit : -1]);
        return [for (final x in r.rows.reversed) _json(x[0])];
      });

  /// Сообщения зашифрованного чата с вложениями, новые сверху: сервер не знает, где там фото, а где голосовое.
  List<Map<String, dynamic>> attached(String chat) => _safe(const [], () => [
        for (final x in _db.select(
            r"SELECT json FROM messages WHERE chat = ? AND (expires IS NULL OR expires > ?) AND json_extract(json, '$.secure') = 1 AND json_extract(json, '$.file') IS NOT NULL ORDER BY at DESC, n DESC LIMIT 500",
            [chat, _now]).rows)
          _json(x[0]),
      ]);

  /// Поиск по тексту, новые сверху; [chat] — только в нём.
  List<Map<String, dynamic>> search(String q, {String? chat}) => _safe(const [], () => [
        for (final x in _db.select(
            'SELECT json FROM messages WHERE (?1 IS NULL OR chat = ?1) AND (expires IS NULL OR expires > ?2) AND instr(text, ?3) > 0 ORDER BY at DESC, n DESC LIMIT 60',
            [chat, _now, fold(q)]).rows)
          _json(x[0]),
      ]);

  static Map<String, dynamic> _json(Object? s) => jsonDecode(s! as String) as Map<String, dynamic>;

  // ——— Неотправленное ———

  File file(String nonce, int i) => File('${_files.path}/$nonce.$i');

  void hold(String nonce, String chat, Map<String, dynamic> data) => _safe(
      null,
      () => _db.execute('INSERT INTO outbox(nonce, chat, json) VALUES(?, ?, ?) ON CONFLICT(nonce) DO UPDATE SET json = excluded.json', [nonce, chat, jsonEncode(data)]));

  /// Сообщение ушло или отменено: убрать его и [files] вложений.
  Future<void> release(String nonce, int files) async {
    _safe(null, () => _db.execute('DELETE FROM outbox WHERE nonce = ?', [nonce]));
    for (var i = 0; i < files; i++) {
      await file(nonce, i).delete().then<void>((_) {}, onError: (_) {});
    }
  }

  List<Held> get held => _safe(const [], () => [
        for (final r in _db.select('SELECT nonce, chat, json FROM outbox ORDER BY n')) (nonce: r['nonce'] as String, chat: r['chat'] as String, data: _json(r['json'])),
      ]);

  /// Вложения без сообщения: приложение закрыли посреди записи.
  void sweep() {
    final known = {for (final r in held) r.nonce};
    try {
      for (final f in _files.listSync()) {
        if (!known.contains(f.uri.pathSegments.last.split('.').first)) f.deleteSync();
      }
    } on FileSystemException {
      // Попробуем при следующем запуске.
    }
  }
}
