import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/logo.dart';
import 'package:messenger/theme.dart';

void main() {
  test('хвостик заканчивается внутри линии, в точке (92, 76)', () {
    expect(Logo.tailAt, inExclusiveRange(0, Logo.length));
    expect((Logo.pointAt(Logo.tailAt / Logo.length) - const Offset(92, 76)).distance, lessThan(.5));
  });

  test('пузырь долетает до пера ровно в момент, когда перо проходит его участок', () {
    for (final y in [.1, .5, .82]) {
      expect(Motion.pen(Motion.penInverse(y)), closeTo(y, 1e-6));
    }
  });
}
