import 'dart:ui';

/// Логотип Galinka из public/icon.svg в единицах 128 × 128:
/// «G» одной линией, которая заканчивается хвостиком пузыря, и точка.
abstract final class Logo {
  static const box = 128.0;
  static const stroke = 11.0;
  static const dot = Offset(70, 68);
  static const dotRadius = 5.0;

  /// Точка в тёмном зазоре между точкой и линией: туда пролетает камера.
  static const gap = Offset(60, 68);

  static final Path line = _line(full: true);

  /// Заливка хвостика: линия уходит к кончику и возвращается, а середина без неё осталась бы дыркой.
  static final Path tail = Path()
    ..moveTo(81, 90)
    ..lineTo(96, 95)
    ..lineTo(92, 76)
    ..close();

  static final PathMetric _metric = line.computeMetrics().first;
  static double get length => _metric.length;

  /// Где по длине линии заканчивается хвостик.
  static final double tailAt = _line(full: false).computeMetrics().first.length;

  static Offset pointAt(double fraction) => _metric.getTangentForOffset(length * fraction)!.position;
  static Path partial(double fraction) => _metric.extractPath(0, length * fraction);

  static Path _line({required bool full}) {
    final p = Path()
      ..moveTo(89, 42)
      ..cubicTo(67, 20, 29, 38, 34, 67)
      ..cubicTo(37, 90, 60, 100, 81, 90)
      ..lineTo(96, 95)
      ..lineTo(92, 76);
    if (full) {
      p
        ..cubicTo(83, 86, 67, 90, 56, 80)
        ..cubicTo(42, 67, 53, 46, 70, 49)
        ..cubicTo(75, 50, 79, 52, 82, 56);
    }
    return p;
  }

  /// Рисует логотип в квадрате [rect]: линию до доли [drawn] и точку в масштабе [dotScale].
  static void paint(Canvas canvas, Rect rect, Color color, {double drawn = 1, double dotScale = 1}) {
    final k = rect.width / box;
    canvas
      ..save()
      ..translate(rect.left, rect.top)
      ..scale(k);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (drawn > 0) canvas.drawPath(drawn >= 1 ? line : partial(drawn), pen);
    if (length * drawn >= tailAt) canvas.drawPath(tail, Paint()..color = color);
    if (dotScale > 0) canvas.drawCircle(dot, dotRadius * dotScale, Paint()..color = color);
    canvas.restore();
  }
}
