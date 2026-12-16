import 'package:flutter/widgets.dart';

import 'appearance.dart';
import 'icons.dart';

/// Линейные рисунки для пустых экранов и просьб о доступе: одна тонкая линия, контур светлее,
/// детали внутри тусклее; замкнутая фигура поверх другой перекрывает нижнюю. Поле 64 × 64.
enum Figure {
  chat(
    ['M14 14h26a6 6 0 0 1 6 6v12a6 6 0 0 1-6 6H22l-6 6v-6h-2a6 6 0 0 1-6-6V20a6 6 0 0 1 6-6Z', 'M30 30h22a6 6 0 0 1 6 6v8a6 6 0 0 1-6 6h-2v6l-6-6H30a6 6 0 0 1-6-6v-8a6 6 0 0 1 6-6Z'],
    'M15 23h18M15 29h11M35 40h2M40 40h2M45 40h2',
  ),
  search(['M28 14a14 14 0 1 0 0 28a14 14 0 1 0 0-28ZM38 38l12 12'], 'M21 26h14M21 31h9'),
  archive(['M10 16h44v10H10Z', 'M13 26v24h38V26'], 'M27 34h10'),
  photo(['M10 14h44v36H10Z'], 'M14 46l12-12 8 8 6-6 10 10M42 20a4 4 0 1 0 0 8a4 4 0 1 0 0-8Z'),
  file(['M18 8h20l10 10v38H18Z', 'M38 8v10h10'], 'M24 30h18M24 36h18M24 42h11'),
  voice(['M14 22h36a10 10 0 0 1 0 20H14a10 10 0 0 1 0-20Z'], 'M20 29v6M25 27v10M30 30v4M35 26v12M40 29v6M45 31v2'),
  mic(['M32 8a8 8 0 0 1 8 8v16a8 8 0 0 1-16 0V16a8 8 0 0 1 8-8Z', 'M16 30a16 16 0 0 0 32 0M32 46v10M24 56h16'], 'M28 18h8M28 23h8');

  const Figure(this.shapes, this.details);

  /// Контуры по порядку снизу вверх: каждый сперва заливается фоном и закрывает то, что под ним.
  final List<String> shapes;
  final String details;
}

class Hairline extends StatelessWidget {
  const Hairline(this.figure, {super.key, this.size = 96});

  final Figure figure;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox.square(dimension: size, child: CustomPaint(painter: _Painter(figure, p.bg, p.text2, p.line2)));
  }
}

class _Painter extends CustomPainter {
  _Painter(this.f, this.bg, this.lit, this.dim);

  final Figure f;
  final Color bg, lit, dim;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 64;
    canvas.scale(k);
    // Толщина одна при любом размере рисунка — та самая «волосяная» линия.
    Paint line(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3 / k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final (i, s) in f.shapes.indexed) {
      final path = svgPath(s);
      // Замкнутая фигура поверх другой закрывает её фоном; первую не заливаем — фон под ней бывает любым.
      if (i > 0 && s.endsWith('Z')) canvas.drawPath(path, Paint()..color = bg);
      canvas.drawPath(path, line(lit));
    }
    canvas.drawPath(svgPath(f.details), line(dim));
  }

  @override
  bool shouldRepaint(_Painter old) => old.f != f || old.bg != bg || old.lit != lit || old.dim != dim;
}

/// Пустой экран: рисунок, заголовок, строка пояснения.
class EmptyState extends StatelessWidget {
  const EmptyState(this.figure, this.title, {super.key, this.sub, this.size = 96});

  final Figure figure;
  final String title;
  final String? sub;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Hairline(figure, size: size),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text)),
        if (sub != null) ...[
          const SizedBox(height: 4),
          Text(sub!, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.35, color: p.text2)),
        ],
      ]),
    );
  }
}
