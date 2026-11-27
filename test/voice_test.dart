import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/voice.dart';

void main() {
  test('волна сжимается до числа столбиков и сохраняет пики', () {
    final wave = [for (var i = 0; i < 100; i++) i == 57 ? 1.0 : .1];
    final bars = compressWave(wave, 10);
    expect(bars, hasLength(10));
    expect(bars[5], 1.0);
    expect(bars.where((b) => b == 1.0), hasLength(1));
    expect(compressWave([.2, .4]), [.2, .4]);
  });

  test('время голосового', () {
    expect(formatSeconds(7), '0:07');
    expect(formatSeconds(75), '1:15');
  });
}
