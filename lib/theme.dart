import 'package:flutter/widgets.dart';

import 'prefs.dart';

/// Кривые из motion в токенах.
/// Опасное действие: удалить, отменить запись. Один цвет на всё приложение.
const danger = Color(0xFFFF453A);

abstract final class Motion {
  /// Длительность короткой анимации; с «Меньше анимации» (своей или системной) — 1 мс: всё сразу на месте.
  /// Не ноль: AnimatedSize с нулевой длительностью падает при перестройке.
  static Duration ms(int v) => Prefs.i.still ? const Duration(milliseconds: 1) : Duration(milliseconds: v);

  /// Шкала длительностей: отклик (нажатие, счётчик), смена содержимого, раскрытие, крупное движение.
  /// Новые анимации берут одну из них; своё число — только у жестов и долгих сцен.
  static Duration get fast => ms(160);
  static Duration get short => ms(220);
  static Duration get medium => ms(280);
  static Duration get long => ms(380);

  static const screen = Cubic(.2, .8, .2, 1);

  /// Сдвиг экрана: мягче [screen] на старте, чтобы первый кадр не прыгал на четверть ширины.
  static const slide = Cubic(.3, .7, .1, 1);
  /// Появление: быстрый старт и мягкая посадка без перелёта.
  static const pop = Cubic(.22, 1, .36, 1);

  /// Пружина с перелётом — только для микрофона и замка записи: там она объясняет жест.
  static const spring = Cubic(.34, 1.35, .64, 1);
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
