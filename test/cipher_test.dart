import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/cipher.dart';

void main() {
  test('файл открывается только целым и своим ключом', () async {
    const mb = 1 << 20;
    final key = FileCipher.newKey();
    for (final size in [1, mb - 1, mb, mb + 1, 2 * mb + 5]) {
      final b = Uint8List.fromList(List.generate(size, (i) => i * 31 % 251)), s = await FileCipher.seal(key, b);
      expect(s.length, size + 16 * (size / mb).ceil());
      expect(await FileCipher.seal(key, b), s); // загрузку можно продолжить после перезапуска
      expect(await FileCipher.open(key, s), b);
      Future<void> refuses(Uint8List x, [Uint8List? k]) => expectLater(FileCipher.open(k ?? key, x), throwsFormatException);
      await refuses(s, FileCipher.newKey());
      await refuses(Uint8List.fromList(s)..[size ~/ 2] ^= 1);
      await refuses(Uint8List.sublistView(s, 0, s.length - 1));
      if (size > mb) await refuses(Uint8List.sublistView(s, 0, mb + 16)); // ровно один кусок: остальное отрезали
      if (size > 2 * mb) await refuses(Uint8List.fromList([...s.sublist(mb + 16, 2 * mb + 32), ...s.sublist(0, mb + 16), ...s.sublist(2 * mb + 32)]));
    }
    await expectLater(FileCipher.open(key, Uint8List(0)), throwsFormatException);
    final big = Uint8List(20 * mb), w = Stopwatch()..start();
    await FileCipher.open(key, await FileCipher.seal(key, big));
    // ignore: avoid_print
    print('20 МБ туда и обратно: ${w.elapsedMilliseconds} мс');
  });
}
