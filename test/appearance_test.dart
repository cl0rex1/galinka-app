import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/appearance.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  test('свой цвет в светлой теме затемняется до читаемого на фоне', () {
    for (final c in [const Color(0xFFFFF176), const Color(0xFF80DEEA), const Color(0xFFFF8FC4)]) {
      expect(contrast(Accent.custom(c).light, const Color(0xFFF5F4F1)), greaterThanOrEqualTo(4.5));
    }
  });

  test('текст на акценте — тот из чёрного и белого, у кого контраст выше', () {
    for (final a in Accent.all) {
      for (final c in [a.dark, a.light]) {
        final on = Palette.onColor(c), other = on == const Color(0xFFFFFFFF) ? const Color(0xFF0B0B0C) : const Color(0xFFFFFFFF);
        expect(contrast(on, c), greaterThanOrEqualTo(contrast(other, c)));
      }
    }
  });
}
