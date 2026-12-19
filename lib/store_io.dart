import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

/// База, зашифрованная ключом [key] (64 шестнадцатеричных знака).
CommonDatabase? openDb(String path, String key) {
  final db = sqlite3.open(path);
  try {
    // Обычный SQLite молча пропустит ключ и оставит переписку открытой. Без шифрования базы лучше не иметь совсем.
    if (db.select('PRAGMA cipher').isEmpty) throw UnsupportedError('SQLite без шифрования');
    db.execute("PRAGMA key = 'raw:$key'");
    db.select('SELECT count(*) FROM sqlite_master'); // ключ не подошёл — узнаем сразу
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
}
