import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'auth.dart';
import 'galinka_mark.dart';
import 'home.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

// Тайминги первого запуска (в секундах):
// 0.00..1.95 — 3D-пролёт широкоугольной камеры перед буквами справа налево и выравнивание по центру.
// 1.95..2.22 — короткая пауза на ровном логотипе Galinka.
// 2.22..3.52 — сворачивание Galinka → G (буквы уходят в базовую линию, точка влетает в G).
// 3.40 — появляются кнопки; по нажатию камера влетает сквозь просвет внутри G.
const _flybySec = 1.95;
const _holdWordSec = 0.27;
const _morphStartSec = _flybySec + _holdWordSec; // 2.22
const _morphDurSec = 1.32;
const _revealSec = _morphStartSec + 1.18; // 3.40
const _diveMs = 820.0;
const _diveScale = 110.0;

const _easeTravel = Cubic(0.52, 0.0, 0.14, 1.0);
const _easeSettle = Cubic(0.16, 0.84, 0.30, 1.0);
const _easeTuck = Cubic(0.55, 0.0, 0.25, 1.0);
const _easeCamera = Cubic(0.32, 0.0, 0.16, 1.0);
const _easeDotFlight = Cubic(0.38, 0.06, 0.20, 1.0);

double _cubic1d(double t, double p0, double p1, double p2, double p3) {
  final mt = 1 - t;
  return mt * mt * mt * p0 + 3 * mt * mt * t * p1 + 3 * mt * t * t * p2 + t * t * t * p3;
}

Offset _cubic2d(double t, Offset p0, Offset p1, Offset p2, Offset p3) =>
    Offset(_cubic1d(t, p0.dx, p1.dx, p2.dx, p3.dx), _cubic1d(t, p0.dy, p1.dy, p2.dy, p3.dy));

Offset _cubic2dDeriv(double t, Offset p0, Offset p1, Offset p2, Offset p3) {
  final mt = 1 - t;
  return Offset(
    3 * mt * mt * (p1.dx - p0.dx) + 6 * mt * t * (p2.dx - p1.dx) + 3 * t * t * (p3.dx - p2.dx),
    3 * mt * mt * (p1.dy - p0.dy) + 6 * mt * t * (p2.dy - p1.dy) + 3 * t * t * (p3.dy - p2.dy),
  );
}

/// Состояние сцены вступления: без перестройки виджетов на каждом кадре.
class _IntroScene extends ChangeNotifier {
  double elapsedSec = 0;
  double? diveElapsedMs;
  bool stillG = false;

  void tick() => notifyListeners();
}

/// Параметры 3D-камеры и морфинга — вынесены для прозрачности и модульных тестов.
@visibleForTesting
class IntroRig {
  static double heroGSize(Size size) => (size.shortestSide * 0.38).clamp(136.0, 168.0);
  static double wordBaseScale(Size size) => (size.width * 0.86).clamp(240.0, 520.0) / GalinkaMark.wordWidth;
  static Offset logoCenter(Size size) => Offset(size.width / 2, size.height * 0.44);

  /// Позиция и масштаб точки в мировых координатах логотипа во время перелёта i → G.
  static ({Offset pos, double scaleX, double scaleY, double angle}) dotState(double morphSec, double gHeroMult) {
    const startSec = 0.14;
    const landSec = 1.04;
    final p0 = Offset(GalinkaMark.iDot.cx, GalinkaMark.iDot.cy);
    final p3 = Offset.zero; // финальный центр G

    if (morphSec <= startSec) {
      // Короткий толчок-предвосхищение вместе с ножкой i перед взлётом.
      final prep = ((morphSec - 0.06) / (startSec - 0.06)).clamp(0.0, 1.0);
      final dip = math.sin(math.pi * prep);
      return (pos: p0 + Offset(0, 5.0 * dip), scaleX: 1 + 0.08 * dip, scaleY: 1 - 0.08 * dip, angle: 0);
    }

    final finalDotScale = GalinkaMark.dotScaleInG * gHeroMult;

    if (morphSec < landSec) {
      final raw = ((morphSec - startSec) / (landSec - startSec)).clamp(0.0, 1.0);
      final u = _easeDotFlight.transform(raw);
      // Точка взлетает вверх-вправо, заходит на линию −22° прямо перед раскрытием G
      // и чисто влетает через проём прямо в центр (0, 0).
      final p1 = Offset(150 * gHeroMult.clamp(1.0, 1.6), -255 * gHeroMult.clamp(1.0, 1.45));
      final p2 = Offset(215 * gHeroMult, -87 * gHeroMult); // ровно по лучу −22.0° сквозь раскрытие G!
      final pos = _cubic2d(u, p0, p1, p2, p3);
      final deriv = _cubic2dDeriv(u, p0, p1, p2, p3);
      final angle = math.atan2(deriv.dy, deriv.dx);

      final base = ui.lerpDouble(1.0, finalDotScale, math.pow(u, 0.75).toDouble())!;
      // Лёгкое сжатие ровно в момент прохождения проёма G (raw ~ 0.78..0.88), чтобы не касаться кромок.
      final mouthBell = math.exp(-math.pow((raw - 0.82) / 0.10, 2));
      final stretch = math.sin(math.pi * raw);
      final sx = base * (1 + 0.12 * stretch) * (1 - 0.16 * mouthBell);
      final sy = base * (1 - 0.09 * stretch) * (1 - 0.30 * mouthBell);
      return (pos: pos, scaleX: sx, scaleY: sy, angle: angle);
    }

    // Мягкий упругий отклик при посадке точки в центр G.
    final settle = ((morphSec - landSec) / 0.24).clamp(0.0, 1.0);
    final pop = math.sin(math.pi * settle) * (1 - settle);
    final s = finalDotScale * (1 + 0.12 * pop);
    return (pos: p3, scaleX: s, scaleY: s, angle: 0);
  }

  /// Позиция, масштаб и лёгкий крен буквы G в мировых координатах логотипа.
  static ({Offset pos, double scale, double rot}) gState(double morphSec, double gHeroMult) {
    const moveStart = 0.38;
    const moveEnd = 1.04;
    if (morphSec <= moveStart) {
      return (pos: GalinkaMark.gWordCenter, scale: 1.0, rot: 0.0);
    }
    final raw = ((morphSec - moveStart) / (moveEnd - moveStart)).clamp(0.0, 1.0);
    final pos = Offset.lerp(GalinkaMark.gWordCenter, Offset.zero, _easeTravel.transform(raw))!;
    final scale = ui.lerpDouble(1.0, gHeroMult, _easeSettle.transform(raw))!;
    // Лёгкий инерционный наклон при разгоне и мягкий доводчик в 0°.
    double rot = 0;
    if (morphSec < moveEnd + 0.22) {
      final rRaw = ((morphSec - moveStart) / (moveEnd - moveStart + 0.22)).clamp(0.0, 1.0);
      rot = math.sin(math.pi * 1.45 * rRaw) * math.pow(1 - rRaw, 1.6) * 0.085;
    }
    return (pos: pos, scale: scale, rot: rot);
  }
}

class _IntroPainter extends CustomPainter {
  _IntroPainter(this.s, this.p) : super(repaint: s);
  final _IntroScene s;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final center = IntroRig.logoCenter(size);
    final heroSize = IntroRig.heroGSize(size);
    final baseScale = IntroRig.wordBaseScale(size);
    final gHeroMult = (heroSize / GalinkaMark.gSize) / baseScale;

    final dive = s.diveElapsedMs == null ? 0.0 : (s.diveElapsedMs! / _diveMs).clamp(0.0, 1.0);
    if (dive > 0) {
      // Камера влетает прямо в тёмный просвет внутри G между точкой и левой дугой.
      final k = heroSize / GalinkaMark.gSize;
      final focus = center + GalinkaMark.gDiveOffset * k;
      final z = 1 + (_diveScale - 1) * Motion.dive.transform(dive);
      canvas
        ..save()
        ..translate(focus.dx, focus.dy)
        ..scale(z)
        ..translate(-focus.dx, -focus.dy);
    }

    if (s.stillG) {
      GalinkaMark.paintG(canvas, center, heroSize, p.text);
    } else {
      _paintFirstLaunch(canvas, size, center, baseScale, gHeroMult, s.elapsedSec);
    }

    if (dive > 0) {
      canvas.restore();
      final veil = ((dive * _diveMs - 600) / 220).clamp(0.0, 1.0);
      if (veil > 0) {
        canvas.drawRect(Offset.zero & size, Paint()..color = p.bg.withValues(alpha: veil));
      }
    }
  }

  void _paintFirstLaunch(Canvas canvas, Size size, Offset center, double baseScale, double gHeroMult, double t) {
    // Плавный вход без резкого появления на первом кадре.
    final introAlpha = (t / 0.24).clamp(0.0, 1.0);
    if (introAlpha <= 0) return;

    // 1) 3D широкоугольный пролёт камеры справа налево вдоль букв и выход в центр.
    final camU = (t / _flybySec).clamp(0.0, 1.0);
    final camP = _easeCamera.transform(camU);

    // Камера стартует низко в правом нижнем углу (ультраширокий ракурс снизу вверх:
    // нижняя часть букв заметно крупнее и ближе верхней), проезжает вдоль слова до G и встаёт по центру.
    final focusX = _cubic1d(camP, 500, 130, -440, 0);
    final focusY = _cubic1d(camP, 110, 66, 14, 0);
    final zoom = _cubic1d(camP, 2.75, 2.40, 1.32, 1.0);
    final rotY = _cubic1d(camP, -0.72, -0.56, -0.14, 0.0); // правый край ближе к камере
    final rotX = _cubic1d(camP, 0.82, 0.60, 0.14, 0.0); // выраженный нижний ракурс (~47°): низ букв значительно крупнее верха
    final rotZ = _cubic1d(camP, 0.06, 0.04, 0.01, 0.0); // лёгкий кинематографичный завал горизонта

    // Ультраширокоугольное фокусное расстояние: сильная перспектива без обрезки ближней плоскости.
    final focal = (size.shortestSide * 0.78).clamp(260.0, 440.0);
    final cam = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..setEntry(3, 2, -1 / focal)
      ..rotateZ(rotZ)
      ..rotateX(rotX)
      ..rotateY(rotY)
      ..scaleByDouble(baseScale * zoom, baseScale * zoom, baseScale * zoom, 1)
      ..translateByDouble(-focusX, -focusY, 0, 1);

    final morphSec = math.max(0.0, t - _morphStartSec);

    canvas
      ..save()
      ..transform(cam.storage);

    // Плавный 3D-объём (сплошная экструзия в глубину), который незаметно растворяется при выравнивании камеры.
    final depthStrength = math.max(rotY.abs() / 0.72, rotX.abs() / 0.82).clamp(0.0, 1.0);
    if (depthStrength > 0.01 && morphSec == 0) {
      const steps = 10;
      const maxDepth = 30.0;
      for (var i = steps; i >= 1; i--) {
        final f = i / steps;
        final dz = -maxDepth * f * depthStrength;
        final shade = Color.lerp(p.text, p.bg, 0.62 + 0.30 * f)!;
        final sliceM = Matrix4.identity()..translateByDouble(0, 0, dz, 1);
        canvas
          ..save()
          ..transform(sliceM.storage);
        _drawWordmark(canvas, morphSec, gHeroMult, shade.withValues(alpha: introAlpha), drawRipple: false);
        canvas.restore();
      }
    }

    _drawWordmark(canvas, morphSec, gHeroMult, p.text.withValues(alpha: introAlpha), drawRipple: true);

    canvas.restore();
  }

  void _drawWordmark(Canvas canvas, double morphSec, double gHeroMult, Color color, {required bool drawRipple}) {
    final fill = Paint()..color = color;

    // 1. Тонкое импульсное кольцо в момент посадки точки в центр G.
    if (drawRipple && morphSec >= 1.02 && morphSec <= 1.48) {
      final ru = ((morphSec - 1.02) / 0.46).clamp(0.0, 1.0);
      final easeR = _easeSettle.transform(ru);
      final alpha = (ru < 0.15 ? ru / 0.15 : 1 - (ru - 0.15) / 0.85).clamp(0.0, 1.0) * 0.28;
      final radius = (GalinkaMark.gSize * 0.5 * gHeroMult) * ui.lerpDouble(0.96, 1.46, easeR)!;
      final stroke = ui.lerpDouble(4.0, 0.8, easeR)! * gHeroMult;
      canvas.drawCircle(
        Offset.zero,
        radius,
        Paint()
          ..color = color.withValues(alpha: color.a * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }

    // 2. Буквы alinka — уходят вниз за общую базовую линию волной справа налево.
    if (morphSec < 0.62) {
      canvas
        ..save()
        ..clipRect(const Rect.fromLTRB(-900, -500, 900, GalinkaMark.baselineY));

      const specs = [
        ('a2', GalinkaMark.a2, 0.00, 0.36, 195.0, 0.0),
        ('k', GalinkaMark.k, 0.05, 0.41, 248.0, -0.055),
        ('n', GalinkaMark.n, 0.10, 0.46, 190.0, 0.0),
        ('i', GalinkaMark.i, 0.15, 0.49, 185.0, 0.0),
        ('l', GalinkaMark.l, 0.19, 0.54, 255.0, 0.0),
        ('a1', GalinkaMark.a1, 0.23, 0.58, 195.0, 0.0),
      ];

      for (final (key, g, start, end, dropY, tilt) in specs) {
        if (morphSec >= end) continue;
        final raw = ((morphSec - start) / (end - start)).clamp(0.0, 1.0);
        final e = _easeTuck.transform(raw);
        final dy = dropY * e;
        final dx = -16.0 * e;
        var sx = ui.lerpDouble(1.0, 0.94, e)!;
        var sy = ui.lerpDouble(1.0, 0.90, e)!;

        // Ножка i слегка приседает и выталкивает точку вверх в момент запуска (0.06..0.20).
        if (key == 'i' && morphSec >= 0.06 && morphSec <= 0.22) {
          final p = ((morphSec - 0.06) / 0.16).clamp(0.0, 1.0);
          final spring = math.sin(math.pi * 2 * p) * (1 - p);
          sx *= 1 + 0.05 * spring;
          sy *= 1 - 0.09 * spring;
        }

        final alpha = raw > 0.76 ? (1 - (raw - 0.76) / 0.24).clamp(0.0, 1.0) : 1.0;
        if (alpha <= 0) continue;

        canvas
          ..save()
          ..translate(g.anchorX + dx, g.anchorY + dy)
          ..rotate(tilt * e)
          ..scale(sx, sy)
          ..drawPath(GalinkaMark.letterPaths[key]!, Paint()..color = color.withValues(alpha: color.a * alpha))
          ..restore();
      }
      canvas.restore();
    }

    // 3. Кольцо G — плавно скользит в центр и растёт до финального знака.
    final gs = IntroRig.gState(morphSec, gHeroMult);
    canvas
      ..save()
      ..translate(gs.pos.dx, gs.pos.dy)
      ..rotate(gs.rot)
      ..scale(gs.scale)
      ..drawPath(GalinkaMark.gRingPath, fill)
      ..restore();

    // 4. Одна фирменная точка: стоит над i, перелетает сквозь проём G и встаёт в центр G.
    final ds = IntroRig.dotState(morphSec, gHeroMult);
    canvas
      ..save()
      ..translate(ds.pos.dx, ds.pos.dy)
      ..rotate(ds.angle)
      ..scale(ds.scaleX, ds.scaleY)
      ..drawPath(GalinkaMark.iDotPath, fill)
      ..restore();
  }

  @override
  bool shouldRepaint(_IntroPainter old) => old.p != p;
}

/// Первый запуск: 3D-пролёт широкоугольной камеры перед буквами Galinka справа налево,
/// выравнивание по центру, переход Galinka → G и появление кнопок.
/// Следующие запуски: сразу логотип G, после загрузки появляются кнопки.
/// При нажатии «Регистрация» или «Вход» камера влетает сквозь просвет внутри G.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.firstLaunch, required this.ready, required this.onSeen});

  final bool firstLaunch;
  final Future<void> ready;
  final VoidCallback onSeen;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> with SingleTickerProviderStateMixin {
  final _scene = _IntroScene();
  late final Ticker _ticker = createTicker(_onFrame);

  Duration? _diveStart;
  bool _entry = false, _done = false, _skipped = false, _busy = false, _readyDone = false;

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    // На повторных запусках сразу стоит чистый знак G с самого первого кадра.
    if (!widget.firstLaunch) _scene.stillG = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _onFrame(Duration elapsed) {
    if (_diveStart != null) {
      _scene.diveElapsedMs = (elapsed - _diveStart!).inMicroseconds / 1000;
      _scene.tick();
      return;
    }
    _scene.elapsedSec = elapsed.inMicroseconds / 1e6;
    _scene.tick();
    if (!_done && _readyDone && _scene.elapsedSec >= _revealSec) {
      _finish(stopAfterRipple: true);
    }
    if (_done && _scene.elapsedSec >= _morphStartSec + _morphDurSec + 0.25) {
      _scene
        ..stillG = true
        ..tick();
      if (_ticker.isActive) _ticker.stop();
    }
  }

  Future<void> _run() async {
    if (!widget.firstLaunch || _reduce) {
      _scene
        ..stillG = true
        ..tick();
      await widget.ready;
      if (!mounted) return;
      _readyDone = true;
      _finish();
      return;
    }

    _ticker.start();
    await widget.ready;
    if (!mounted || _skipped) return;
    _readyDone = true;
    if (_scene.elapsedSec >= _revealSec) {
      _finish(stopAfterRipple: true);
    }
  }

  void _finish({bool stopAfterRipple = false}) {
    if (_done || !mounted) return;
    _done = true;
    if (!stopAfterRipple) {
      _scene
        ..stillG = true
        ..tick();
      if (_ticker.isActive) _ticker.stop();
    }
    setState(() => _entry = true);
    widget.onSeen();
  }

  Future<void> _skip() async {
    if (_skipped || _done) return;
    _skipped = true;
    await widget.ready;
    _finish();
  }

  void _guest() {
    if (_busy || !_entry) return;
    Session.enter();
    Navigator.of(context).pushAndRemoveUntil(riseRoute(const HomeScreen()), (_) => false);
  }

  /// Камера влетает сквозь просвет внутри G, и из глубины появляется экран входа или регистрации.
  Future<void> _enter(bool register) async {
    if (_busy || !_entry) return;
    _busy = true;
    final reduce = _reduce, nav = Navigator.of(context);
    if (!reduce) {
      setState(() => _entry = false);
      if (_ticker.isActive) _ticker.stop();
      _diveStart = Duration.zero;
      _scene
        ..stillG = true
        ..diveElapsedMs = 0
        ..tick();
      _ticker.start();
      await Future<void>.delayed(const Duration(milliseconds: 780));
      if (!mounted) return;
    }
    final closed = nav.push(arriveRoute(AuthScreen(register: register), reduce: reduce));
    if (!reduce) {
      await Future<void>.delayed(const Duration(milliseconds: 720));
      if (!mounted) return;
      if (_ticker.isActive) _ticker.stop();
      _diveStart = null;
      _scene
        ..diveElapsedMs = null
        ..tick();
      setState(() => _entry = true);
    }
    await closed;
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: Semantics(
            label: 'Galinka',
            image: true,
            child: CustomPaint(painter: _IntroPainter(_scene, context.pal)),
          ),
        ),
        Positioned(
          top: pad.top + 6,
          right: 12,
          child: IgnorePointer(
            ignoring: _done,
            child: AnimatedOpacity(
              opacity: _done || !widget.firstLaunch ? 0 : 1,
              duration: Motion.ms(300),
              child: QuietButton('Пропустить', onTap: _skip),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: pad.bottom + 34,
          child: IgnorePointer(
            ignoring: !_entry,
            child: AnimatedSlide(
              offset: _entry ? Offset.zero : const Offset(0, .22),
              duration: Duration(milliseconds: _entry ? 650 : 260),
              curve: _entry ? Motion.screen : Curves.easeIn,
              child: AnimatedOpacity(
                opacity: _entry ? 1 : 0,
                duration: Duration(milliseconds: _entry ? 500 : 260),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Pill('Регистрация', primary: true, onTap: () => _enter(true)),
                  const SizedBox(height: 10),
                  Pill('Вход', onTap: () => _enter(false)),
                  const SizedBox(height: 4),
                  // Сразу к чатам, без почты, пароля и гайда.
                  QuietButton('Без входа', onTap: _guest),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
