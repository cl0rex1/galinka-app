import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/icons.dart';

void main() {
  test('путь SVG: относительные команды, дуги и S считаются как в браузере', () {
    expect(svgPath('M4 20h4L19 9').getBounds(), const Rect.fromLTRB(4, 9, 19, 20));
    expect(svgPath('m2 13 4 4 8-9').getBounds(), const Rect.fromLTRB(2, 8, 14, 17));
    final circle = svgPath('M5 12a7 7 0 1 0 14 0a7 7 0 1 0-14 0Z').getBounds();
    expect(circle.center.dx, closeTo(12, .01));
    expect(circle.width, closeTo(14, .01));
    expect(svgPath('M4 20c1.5-3.5 4.5-5 8-5s6.5 1.5 8 5').getBounds().right, closeTo(20, .01));
  });
}
