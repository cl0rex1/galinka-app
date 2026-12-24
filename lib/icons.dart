import 'package:material_ui/material_ui.dart';

/// Линейные иконки Galinka 24 × 24, штрих 1.8 — те же, что в docs/design/mockups/two-screens.html.
/// Пути записаны как в SVG, чтобы новые иконки переносить из макетов без перерисовки.
abstract final class Ic {
  static String _circle(double x, double y, double r) => 'M${x - r} ${y}a$r $r 0 1 0 ${2 * r} 0a$r $r 0 1 0 ${-2 * r} 0Z';

  static final search = '${_circle(11, 11, 6.5)}M20 20l-4.2-4.2'; // после Z относительный m считался бы от начала круга
  static const pen = 'M4 20h4L19 9a2.8 2.8 0 0 0-4-4L4 16v4Zm9.5-13.5 4 4';
  static const plus = 'M12 5v14M5 12h14';
  static const pin = 'M9 4h6l-1 6 4 3v2H6v-2l4-3-1-6ZM12 15v5';
  static const bookmark = 'M6.5 4h11v16L12 16l-5.5 4V4Z';
  static const mute = 'M15 8.5V5l-5 4H6v6h4l5 4v-4.5M19 9l-4 6m0-6 4 6';
  static const sound = 'M15 5l-5 4H6v6h4l5 4V5ZM18.5 9a4 4 0 0 1 0 6';
  static final at = '${_circle(12, 12, 4)}M16 8v5a2.5 2.5 0 0 0 5 0v-1a9 9 0 1 0-3.5 7.1';
  static const read = 'm2 13 4 4 8-9m-3 8 1 1 8-9';
  static const download = 'M12 4v11M7 10.5l5 5 5-5M5 19.5h14';
  static const clock = 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16Zm0 4v4l3 2';
  static const sent = 'm5 13 4 4 10-11';
  static const chats = 'M20 12a8 8 0 0 1-11.6 7.1L4 20l1-4A8 8 0 1 1 20 12Z';
  static final user = '${_circle(12, 8, 4)}M4 20c1.5-3.5 4.5-5 8-5s6.5 1.5 8 5';
  static final gear = '${_circle(12, 12, 3)}M12 2.8v2.4M12 18.8v2.4M2.8 12h2.4M18.8 12h2.4M5.5 5.5l1.7 1.7M16.8 16.8l1.7 1.7M5.5 18.5l1.7-1.7M16.8 7.2l1.7-1.7';
  static const back = 'm15 5-7 7 7 7';
  static final more = '${_circle(5, 12, .8)}${_circle(12, 12, .8)}${_circle(19, 12, .8)}';
  static const close = 'M6 6l12 12M18 6 6 18';
  static const clip = 'm20 11.5-8 8a5 5 0 0 1-7-7l8.5-8.5a3.3 3.3 0 0 1 4.7 4.7L9.7 17.2a1.7 1.7 0 0 1-2.4-2.4l7.8-7.8';
  static final smile = '${_circle(12, 12, 8.5)}M8.5 14a4.5 4.5 0 0 0 7 0M9 9.5h.01M15 9.5h.01';
  static const mic = 'M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3ZM5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21';
  static final group = '${_circle(9, 8, 3.5)}M2.5 19c1-3.2 3.4-5 6.5-5s5.5 1.8 6.5 5M15.5 4.8a3.5 3.5 0 0 1 0 6.4M17.5 14.4c2 .8 3.4 2.4 4 4.6';
  static final invite = '${_circle(10, 8, 4)}M3 20c1.4-3.4 4-5 7-5 1.3 0 2.5.3 3.5.8M18 14v6M15 17h6';
  static const backspace = 'M9 5h11v14H9l-6-7ZM12 9.5l5 5m0-5-5 5';
  static const keyboard = 'M3 6.5h18v11H3ZM7 10h.01M10.5 10h.01M14 10h.01M17.5 10h.01M8 14h8';
  static const file ='M7 3.5h7l4 4v13H7ZM14 3.5v4h4M9.5 12.5h6M9.5 16h4';
  static final image = 'M4 5h16v14H4ZM4 16l4.5-4.5 4 4 2.5-2.5 5 5${_circle(15, 9, 1.5)}';
  static const play = 'M8.5 6.2v11.6a.7.7 0 0 0 1.1.6l8.6-5.8a.7.7 0 0 0 0-1.2L9.6 5.6a.7.7 0 0 0-1.1.6Z';
  static const pause = 'M9 6.5v11M15 6.5v11';
  static const lock = 'M6.5 11h11v8.5h-11ZM8.5 11V8a3.5 3.5 0 0 1 7 0v3';
  static const up = 'm7 14 5-5 5 5';
  static const copy ='M9 9h10v10H9ZM5 15V5h10';
  static const archive = 'M4 5h16v4H4ZM5.5 9v10h13V9M12 11.5v5m-2.5-2.5 2.5 2.5 2.5-2.5';
  static const unarchive = 'M4 5h16v4H4ZM5.5 9v10h13V9M12 16.5v-5m-2.5 2.5 2.5-2.5 2.5 2.5';
  static const trash = 'M5 7h14M10 7V4.5h4V7M7 7l1 13h8l1-13';
  static const forward = 'M15 7l5 5-5 5M20 12H10a6 6 0 0 0-6 6v1';
  static final select = '${_circle(12, 12, 8.5)}M8.3 12.3l2.5 2.5 4.9-5.3';
  static const reply ='M9 7 4 12l5 5M4 12h10a6 6 0 0 1 6 6v1';
  static const send = 'M12 19V5M6 11l6-6 6 6';
  static const palette = 'M12 3a9 9 0 0 0 0 18c1.1 0 1.8-.9 1.4-1.9-.5-1.3.3-2.6 1.7-2.6H17a4 4 0 0 0 4-4c0-5-4-9.5-9-9.5ZM7.5 11.5h.01M10 7.5h.01M15 8h.01';
  static const bell = 'M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 2h-15ZM10 20.5a2.2 2.2 0 0 0 4 0';
  static const shield = 'M12 3.5 5 6v5.5c0 4.2 2.9 7.6 7 9 4.1-1.4 7-4.8 7-9V6Z';
  static const phone = 'M8 3h8a1.5 1.5 0 0 1 1.5 1.5v15A1.5 1.5 0 0 1 16 21H8a1.5 1.5 0 0 1-1.5-1.5v-15A1.5 1.5 0 0 1 8 3ZM11 18h2';
  static const screen = 'M3.5 5h17v11h-17ZM12 16v4M8.5 20h7';
  static const link = 'M10 14a4 4 0 0 0 6 .4l2.6-2.6a4 4 0 0 0-5.6-5.6l-1.4 1.4M14 10a4 4 0 0 0-6-.4l-2.6 2.6a4 4 0 0 0 5.6 5.6l1.4-1.4';
  static const down = 'm6 9.5 6 6 6-6';
  static final info = '${_circle(12, 12, 8.5)}M12 11v5.5M12 7.8h.01';
  static const next = 'm9 5 7 7-7 7';
  static const check = 'm5 12.5 4.5 4.5L19 7';
  static const data = 'M4.5 6.5c0-1.7 3.4-3 7.5-3s7.5 1.3 7.5 3-3.4 3-7.5 3-7.5-1.3-7.5-3ZM4.5 6.5v11c0 1.7 3.4 3 7.5 3s7.5-1.3 7.5-3v-11M4.5 12c0 1.7 3.4 3 7.5 3s7.5-1.3 7.5-3';
  static const logout = 'M10 4.5H5.5v15H10M14.5 8l4 4-4 4M18.5 12H9';
}

class Icon24 extends StatelessWidget {
  const Icon24(this.path, {super.key, this.size = 24, this.color, this.stroke = 1.8});

  final String path;
  final double size, stroke;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _IconPainter(svgPath(path), color ?? DefaultTextStyle.of(context).style.color!, stroke)),
      );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.path, this.color, this.stroke);

  final Path path;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.color != color || old.path != path || old.stroke != stroke;
}

final _cache = <String, Path>{};

/// Путь SVG → Path: M L H V C S Q A Z, абсолютные и относительные.
Path svgPath(String d) => _cache.putIfAbsent(d, () {
      final tokens = RegExp(r'[MmLlHhVvCcSsQqAaZz]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m.group(0)!).toList();
      final p = Path();
      var i = 0, cmd = 'M';
      var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, cx2 = 0.0, cy2 = 0.0;
      bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
      double n() => double.parse(tokens[i++]);
      while (i < tokens.length) {
        if (isCmd(tokens[i])) cmd = tokens[i++];
        final rel = cmd == cmd.toLowerCase();
        final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
        switch (cmd.toUpperCase()) {
          case 'M':
            x = ox + n();
            y = oy + n();
            p.moveTo(x, y);
            sx = x;
            sy = y;
            cmd = rel ? 'l' : 'L'; // дальнейшие пары — это линии
          case 'L':
            x = ox + n();
            y = oy + n();
            p.lineTo(x, y);
          case 'H':
            x = ox + n();
            p.lineTo(x, y);
          case 'V':
            y = oy + n();
            p.lineTo(x, y);
          case 'C':
            final x1 = ox + n(), y1 = oy + n();
            cx2 = ox + n();
            cy2 = oy + n();
            x = ox + n();
            y = oy + n();
            p.cubicTo(x1, y1, cx2, cy2, x, y);
          case 'S':
            final x1 = 2 * x - cx2, y1 = 2 * y - cy2;
            cx2 = ox + n();
            cy2 = oy + n();
            x = ox + n();
            y = oy + n();
            p.cubicTo(x1, y1, cx2, cy2, x, y);
          case 'Q':
            final x1 = ox + n(), y1 = oy + n();
            x = ox + n();
            y = oy + n();
            p.quadraticBezierTo(x1, y1, x, y);
          case 'A':
            final rx = n(), ry = n(), rot = n(), large = n() != 0, sweep = n() != 0;
            x = ox + n();
            y = oy + n();
            p.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: rot, largeArc: large, clockwise: sweep);
          case 'Z':
            p.close();
            x = sx;
            y = sy;
        }
        if (!'CcSs'.contains(cmd)) {
          cx2 = x;
          cy2 = y;
        }
      }
      return p;
    });
