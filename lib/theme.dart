import 'package:flutter/widgets.dart';

/// Цвета тёмной темы «Монохром» из packages/design_tokens/tokens.json.
/// ponytail: значения переписаны руками; генерация Dart из токенов — этап C плана.
abstract final class G {
  static const bg = Color(0xFF0B0B0C);
  static const text = Color(0xFFF2F2F2);
  static const text2 = Color(0xFF8C8C8C);
  static const line = Color(0xFF2E2E2E);
  static const line2 = Color(0xFF3C3C3C);
  static const bubbleIn = Color(0xFF1E1E20);
  static const placeholder = Color(0xFF4A4A4A);
}

/// Кривые из motion в токенах.
abstract final class Motion {
  static const screen = Cubic(.2, .8, .2, 1);
  static const pop = Cubic(.34, 1.35, .64, 1);
  static const fly = Cubic(.55, 0, .25, 1);
  static const dive = Cubic(.7, 0, .84, 0);

  /// Ход пера: разгон и мягкая посадка.
  static double pen(double x) => x < .5 ? 4 * x * x * x : 1 - _cube(-2 * x + 2) / 2;
  static double _cube(double v) => v * v * v;

  /// Обратная к [pen]: когда перо дойдёт до доли длины [y].
  static double penInverse(double y) {
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 30; i++) {
      final m = (lo + hi) / 2;
      pen(m) < y ? lo = m : hi = m;
    }
    return lo;
  }
}
