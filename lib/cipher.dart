import 'dart:math' as math;

import 'package:cryptography/cryptography.dart' show Chacha20, Mac, SecretBox, SecretKey, SecretKeyData;
import 'package:flutter/foundation.dart';

/// Шифр файлов: ChaCha20-Poly1305 кусками по мегабайту. У каждого файла свой случайный ключ, поэтому номер куска служит
/// одноразовым числом, а отметка на последнем не даёт обрезать файл незаметно. Тот же ключ всегда даёт те же байты —
/// прерванная загрузка продолжается с любого места.
abstract final class FileCipher {
  static const _part = 1 << 20, _mac = 16;

  static Uint8List newKey() => Uint8List.fromList(SecretKeyData.random(length: 32).bytes);

  static Future<Uint8List> seal(Uint8List key, Uint8List bytes) => _run(_seal, (key, bytes));

  /// Испорченное, обрезанное или подменённое — [FormatException].
  static Future<Uint8List> open(Uint8List key, Uint8List sealed) => _run(_open, (key, sealed));

  /// Большое — в стороне от экрана.
  static Future<Uint8List> _run(Future<Uint8List> Function((Uint8List, Uint8List)) f, (Uint8List, Uint8List) x) =>
      x.$2.length < 128 * 1024 ? f(x) : compute(f, x);

  static final _box = Chacha20.poly1305Aead();

  static Uint8List _nonce(int n, bool last) => Uint8List(12)
    ..[0] = last ? 1 : 0
    ..buffer.asByteData().setUint32(8, n);

  static Future<Uint8List> _seal((Uint8List, Uint8List) x) async {
    final (key, b) = x;
    final parts = math.max(1, (b.length / _part).ceil()), out = Uint8List(b.length + parts * _mac);
    for (var n = 0, at = 0; n < parts; n++) {
      final end = math.min(b.length, (n + 1) * _part);
      final s = await _box.encrypt(Uint8List.sublistView(b, n * _part, end), secretKey: SecretKey(key), nonce: _nonce(n, n == parts - 1));
      out.setAll(at, s.cipherText);
      out.setAll(at += s.cipherText.length, s.mac.bytes);
      at += _mac;
    }
    return out;
  }

  static Future<Uint8List> _open((Uint8List, Uint8List) x) async {
    final (key, b) = x;
    final parts = (b.length / (_part + _mac)).ceil();
    if (b.length < parts * _mac || parts == 0) throw const FormatException();
    final out = Uint8List(b.length - parts * _mac);
    for (var n = 0; n < parts; n++) {
      final from = n * (_part + _mac), end = math.min(b.length, from + _part + _mac) - _mac;
      if (end < from) throw const FormatException();
      try {
        out.setAll(
          n * _part,
          await _box.decrypt(
            SecretBox(Uint8List.sublistView(b, from, end), nonce: _nonce(n, n == parts - 1), mac: Mac(Uint8List.sublistView(b, end, end + _mac))),
            secretKey: SecretKey(key),
          ),
        );
      } catch (_) {
        throw const FormatException();
      }
    }
    return out;
  }
}
