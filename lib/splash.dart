import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'logo.dart';
import 'theme.dart';

// Тайминги заставки, мс от начала.
const _total = 1750.0;
const _riseEnd = 520.0; // горизонт поднимается к логотипу
const _drawFrom = 420.0, _drawEnd = 1180.0; // вспышка-перо рисует «G»
const _glintFrom = 1120.0, _glintEnd = 1480.0; // блик пробегает по логотипу
const _outFrom = 1430.0; // заставка растворяется в приложение
const _logoSize = 160.0;

/// Логотип там же, где во вступлении: переход в него без скачка.
Rect _logoRect(Size s) => Rect.fromCenter(center: Offset(s.width / 2, s.height * .44), width: _logoSize, height: _logoSize);

double _seg(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

/// Заставка при запуске: из темноты поднимается светящийся горизонт, вспышка на нём становится
/// кончиком пера и рисует «G» светом, по готовому логотипу пробегает блик, и всё растворяется в [child].
/// [child] строится сразу под заставкой, поэтому успевает загрузиться. Касание — пропустить.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({super.key, required this.child});

  final Widget child;

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: _total ~/ 1));
  bool _gone = false, _buzzed = false;

  @override
  void initState() {
    super.initState();
    _c
      ..addListener(_haptic)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) setState(() => _gone = true);
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) return setState(() => _gone = true);
      // Первые кадры тяжёлые: под заставкой строятся чаты. Даём им пройти, чтобы подъём горизонта не дёрнулся.
      Future.delayed(const Duration(milliseconds: 180), () => mounted ? _c.forward() : null);
    });
  }

  /// Лёгкий щелчок, когда выскакивает точка.
  void _haptic() {
    if (!_buzzed && _c.value * _total >= _drawEnd) {
      _buzzed = true;
      HapticFeedback.lightImpact();
    }
  }

  void _skip() {
    if (_c.value * _total < _outFrom) _c.forward(from: _outFrom / _total);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return widget.child;
    // Всегда тёмная, как системный экран запуска: свет виден только на тёмном. В светлую тему просто растворяется.
    final p = Palette.of(Brightness.dark, context.pal.acc);
    return Stack(children: [
      AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final out = Motion.screen.transform(_seg(_c.value * _total, _outFrom, _total));
          return Transform.scale(scale: .97 + .03 * out, child: child);
        },
        child: widget.child,
      ),
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          child: Semantics(label: 'Galinka', image: true, child: CustomPaint(painter: _SplashPainter(_c, p))),
        ),
      ),
    ]);
  }
}

class _SplashPainter extends CustomPainter {
  _SplashPainter(this.a, this.p) : super(repaint: a);
  final Animation<double> a;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final t = a.value * _total, logo = _logoRect(size), k = logo.width / Logo.box;
    final out = Motion.screen.transform(_seg(t, _outFrom, _total));
    final light = Color.lerp(p.text, p.acc, .25)!; // свет чуть тёплый от акцента

    canvas.saveLayer(Offset.zero & size, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - out));
    canvas.drawRect(Offset.zero & size, Paint()..color = p.bg);
    // Уход: логотип летит навстречу, фон гаснет.
    final z = 1 + .08 * out;
    canvas
      ..translate(logo.center.dx, logo.center.dy)
      ..scale(z)
      ..translate(-logo.center.dx, -logo.center.dy);

    final rise = Motion.screen.transform(_seg(t, 0, _riseEnd));
    final draw = Motion.pen(_seg(t, _drawFrom, _drawEnd));
    final start = logo.topLeft + Logo.pointAt(0) * k;

    // 1. Горизонт: дуга огромного круга поднимается снизу к началу линии и стягивается в вспышку.
    final collapse = Curves.easeIn.transform(_seg(t, _drawFrom, _drawFrom + 380));
    if (collapse < 1) {
      final apex = Offset(start.dx, ui.lerpDouble(size.height * .82, start.dy, rise)!);
      final r = size.width * 1.4, half = math.asin((.48 * size.width / r).clamp(0.0, 1.0)) * (1 - collapse);
      final arc = Rect.fromCircle(center: apex + Offset(0, r), radius: r);
      final fade = Curves.easeOut.transform(_seg(t, 0, 260)) * (1 - collapse);
      final shader = ui.Gradient.linear(Offset(apex.dx - size.width * .5, 0), Offset(apex.dx + size.width * .5, 0),
          [light.withValues(alpha: 0), light, light.withValues(alpha: 0)], const [0, .5, 1]);
      canvas
        ..drawArc(
            arc,
            -math.pi / 2 - half,
            half * 2,
            false,
            Paint()
              ..shader = shader
              ..style = PaintingStyle.stroke
              ..strokeWidth = 7
              ..color = light.withValues(alpha: .45 * fade)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9))
        ..drawArc(
            arc,
            -math.pi / 2 - half,
            half * 2,
            false,
            Paint()
              ..shader = shader
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..color = light.withValues(alpha: fade));
      // Свечение под горизонтом, как атмосфера над краем планеты.
      canvas.drawCircle(
          apex + Offset(0, r),
          r,
          Paint()
            ..shader = ui.Gradient.linear(apex, apex + const Offset(0, 120), [light.withValues(alpha: .10 * fade), light.withValues(alpha: 0)]));
    }

    // 2. Перо: линия логотипа светится, пока рисуется, и остывает до обычного цвета.
    final cool = _seg(t, _drawEnd - 100, _glintEnd);
    final dot = Curves.easeOutBack.transform(_seg(t, _drawEnd, _drawEnd + 320));
    if (draw > 0) {
      canvas.saveLayer(
          logo.inflate(40),
          Paint()
            ..imageFilter = ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7)
            ..color = Color.fromRGBO(0, 0, 0, .7 * (1 - cool)));
      Logo.paint(canvas, logo, light, drawn: draw, dotScale: dot);
      canvas.restore();
      _glintedLogo(canvas, logo, t, draw, dot);
    }

    // 3. Вспышка: сначала на вершине горизонта, потом на кончике пера; гаснет, когда линия готова.
    final flare = Curves.easeOut.transform(_seg(t, 120, _riseEnd)) * (1 - Curves.easeIn.transform(_seg(t, _drawEnd - 120, _drawEnd + 160)));
    if (flare > 0) {
      final tip = draw > 0 ? logo.topLeft + Logo.pointAt(draw) * k : Offset(start.dx, ui.lerpDouble(size.height * .82, start.dy, rise)!);
      _flare(canvas, tip, flare, light);
    }
    canvas.restore();
  }

  /// Логотип с бликом: нарисованная линия чуть приглушена, белая полоса проходит по ней наискосок,
  /// как отражение на стекле, и за ней логотип разгорается до полного цвета.
  void _glintedLogo(Canvas canvas, Rect logo, double t, double draw, double dot) {
    final g = _seg(t, _glintFrom, _glintEnd), lit = Curves.easeOut.transform(_seg(t, _glintFrom + 120, _glintEnd + 60));
    final base = Color.lerp(Color.lerp(p.text, p.bg, .42)!, p.text, lit)!;
    if (g <= 0 || g >= 1) return Logo.paint(canvas, logo, base, drawn: draw, dotScale: dot);
    canvas.saveLayer(logo.inflate(20), Paint());
    Logo.paint(canvas, logo, base, drawn: draw, dotScale: dot);
    final x = ui.lerpDouble(logo.left - 90, logo.right + 90, Curves.easeInOut.transform(g))!;
    const shine = Color(0xFFFFFFFF);
    canvas
      ..drawRect(
          logo.inflate(20),
          Paint()
            ..blendMode = BlendMode.srcATop
            ..shader = ui.Gradient.linear(Offset(x - 70, logo.top), Offset(x + 20, logo.bottom),
                [shine.withValues(alpha: 0), shine, shine.withValues(alpha: 0)], const [0, .5, 1]))
      ..restore();
  }

  void _flare(Canvas canvas, Offset c, double s, Color light) {
    canvas.drawCircle(
        c, 22 * s, Paint()..shader = ui.Gradient.radial(c, 22 * s, [light.withValues(alpha: .55 * s), light.withValues(alpha: 0)]));
    void streak(double w, double h) => canvas.drawRect(
        Rect.fromCenter(center: c, width: w, height: h),
        Paint()
          ..shader = ui.Gradient.radial(c, math.max(w, h) / 2, [light.withValues(alpha: s), light.withValues(alpha: 0)])
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6));
    streak(110 * s, 1.6);
    streak(1.6, 46 * s);
    canvas.drawCircle(c, 2.4 * s, Paint()..color = Colors.white.withValues(alpha: s));
  }

  @override
  bool shouldRepaint(_SplashPainter old) => old.p != p || old.a != a;
}
