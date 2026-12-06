import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'auth.dart';
import 'home.dart';
import 'logo.dart';
import 'session.dart';
import 'appearance.dart';
import 'theme.dart';
import 'widgets.dart';

// Тайминги из motion.intro в packages/design_tokens/tokens.json.
const _box = 270.0, _fadeTop = 56.0, _gap = 6.0, _logoSize = 160.0;
const _typingMs = 600, _messageGapMs = 550, _pushMs = 380.0, _popMs = 450.0;
const _leadMs = 560.0, _drawMs = 1500.0, _flyMs = 560.0, _dotMs = 380.0, _holdMs = 450.0;
const _diveMs = 900.0, _diveScale = 120.0;

/// Пузыри без текста: (исходящее, ширина, строк). Узор повторяется, пока грузится приложение.
const _pattern = [(false, 150.0, 1), (true, 196.0, 1), (false, 118.0, 1), (true, 224.0, 2), (false, 168.0, 1), (true, 132.0, 1)];

Rect _boxRect(Size s) => Rect.fromCenter(center: Offset(s.width / 2, s.height * .44), width: _box, height: _box);
Rect _logoRect(Size s) => Rect.fromCenter(center: Offset(s.width / 2, s.height * .44), width: _logoSize, height: _logoSize);

class _Bubble {
  _Bubble(this.out, this.width, this.height, this.born, {this.typing = false});
  final bool out, typing;
  final double width, height, born;

  /// Расстояние от низа квадрата до низа пузыря; при новом сообщении плавно растёт.
  double from = 0, to = 0, moved = 0;
  double bottom(double t) => ui.lerpDouble(from, to, Curves.easeOutCubic.transform(((t - moved) / _pushMs).clamp(0.0, 1.0)))!;
  void moveTo(double value, double t) {
    from = bottom(t);
    to = value;
    moved = t;
  }

  Rect rect(Rect box, double t) => Rect.fromLTWH(out ? box.right - width : box.left, box.bottom - bottom(t) - height, width, height);

  // Полёт в линию логотипа: откуда, куда и когда долетает (от начала рисования).
  Rect? start;
  Offset target = Offset.zero;
  double flyAt = 0;
}

/// Всё вступление — одна сцена и один художник: без перестройки виджетов на каждом кадре.
class _Scene extends ChangeNotifier {
  final _watch = Stopwatch()..start();
  double get now => _watch.elapsedMicroseconds / 1000;
  final bubbles = <_Bubble>[];
  double? drawAt, diveAt;
  bool still = false;
  void tick() => notifyListeners();

  _Bubble push(_Bubble b, {_Bubble? replace}) {
    final t = now;
    final shift = replace == null ? b.height + _gap : b.height - replace.height;
    if (replace == null) {
      bubbles.add(b);
    } else {
      b
        ..from = replace.to
        ..to = replace.to;
      bubbles[bubbles.indexOf(replace)] = b;
    }
    if (shift != 0) {
      for (final o in bubbles) {
        if (!identical(o, b)) o.moveTo(o.to + shift, t);
      }
    }
    bubbles.removeWhere((o) => o.to > _box + 120); // давно ушли за верх квадрата
    return b;
  }

  /// Видимые сообщения по очереди влетают в кончик пера: каждое — когда линия доходит до его участка.
  void startDraw(Size size) {
    final t = now, box = _boxRect(size), logo = _logoRect(size), k = logo.width / Logo.box;
    drawAt = t;
    final seen = [for (final b in bubbles) if (!b.typing && b.rect(box, t).top >= box.top + 40) b];
    for (var i = 0; i < seen.length; i++) {
      final b = seen[i], f = i / seen.length * .82;
      b
        ..start = b.rect(box, t)
        ..flyAt = _leadMs + Motion.penInverse(f) * _drawMs
        ..target = logo.topLeft + Logo.pointAt(f) * k;
    }
  }
}

class _IntroPainter extends CustomPainter {
  _IntroPainter(this.s, this.p) : super(repaint: s);
  final _Scene s;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.now, box = _boxRect(size), logo = _logoRect(size), k = logo.width / Logo.box;
    final dive = s.diveAt == null ? 0.0 : ((t - s.diveAt!) / _diveMs).clamp(0.0, 1.0);
    if (dive > 0) {
      // Камера летит в тёмный зазор между точкой и линией: экран темнеет без шва.
      final f = logo.topLeft + Logo.gap * k, z = 1 + (_diveScale - 1) * Motion.dive.transform(dive);
      canvas
        ..save()
        ..translate(f.dx, f.dy)
        ..scale(z)
        ..translate(-f.dx, -f.dy);
    }
    _chat(canvas, size, box, logo, k, t);
    _logo(canvas, logo, t);
    if (dive > 0) {
      canvas.restore();
      final veil = ((dive * _diveMs - 700) / 200).clamp(0.0, 1.0);
      if (veil > 0) canvas.drawRect(Offset.zero & size, Paint()..color = p.bg.withValues(alpha: veil));
    }
  }

  void _chat(Canvas canvas, Size size, Rect box, Rect logo, double k, double t) {
    if (s.bubbles.isEmpty) return;
    final draw = s.drawAt, sw = Logo.stroke * k;
    canvas.saveLayer(Offset.zero & size, Paint());
    for (final b in s.bubbles) {
      final pop = ((t - b.born) / _popMs).clamp(0.0, 1.0);
      var r = b.rect(box, t), color = b.out ? p.text : p.bubbleIn;
      var alpha = Curves.easeOut.transform(pop), scale = .9 + .1 * Motion.pop.transform(pop), dy = 10 * (1 - Curves.easeOut.transform(pop));
      var big = 20.0, small = 5.0;
      if (b.typing) {
        _typing(canvas, b, r, alpha, scale, dy, logo, k, t);
        continue;
      }
      if (draw != null && b.start != null) {
        // Пузырь сжимается в круг толщиной с линию и становится её частью.
        final u = ((t - draw - (b.flyAt - _flyMs)) / _flyMs).clamp(0.0, 1.0), e = Motion.fly.transform(u);
        r = Rect.lerp(b.start, Rect.fromCenter(center: b.target, width: sw, height: sw), e)!;
        color = Color.lerp(color, p.text, e)!;
        big = ui.lerpDouble(20, sw / 2, e)!;
        small = ui.lerpDouble(5, sw / 2, e)!;
        alpha = u < .82 ? 1 : 1 - (u - .82) / .18;
        scale = 1;
        dy = 0;
      } else if (draw != null) {
        alpha *= 1 - ((t - draw) / 200).clamp(0.0, 1.0); // не попал в квадрат — просто гаснет
      }
      if (alpha <= 0) continue;
      final anchor = b.out ? r.bottomRight : r.bottomLeft;
      canvas
        ..save()
        ..translate(anchor.dx, anchor.dy + dy)
        ..scale(scale)
        ..translate(-anchor.dx, -anchor.dy);
      final rr = RRect.fromRectAndCorners(r,
          topLeft: Radius.circular(big),
          topRight: Radius.circular(big),
          bottomLeft: Radius.circular(b.out ? big : small),
          bottomRight: Radius.circular(b.out ? small : big));
      canvas
        ..drawRRect(rr, Paint()..color = color.withValues(alpha: alpha))
        ..restore();
    }
    // Старые сообщения растворяются у верхнего края невидимого квадрата.
    canvas
      ..drawRect(
          Offset.zero & size,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(Offset(0, box.top), Offset(0, box.top + _fadeTop), const [Color(0x00000000), Color(0xFF000000)]))
      ..restore();
  }

  /// «Печатает…»: три точки прыгают, а в конце слетаются в точку логотипа.
  void _typing(Canvas canvas, _Bubble b, Rect r, double alpha, double scale, double dy, Rect logo, double k, double t) {
    final draw = s.drawAt, end = draw == null ? 0.0 : draw + _leadMs + _drawMs;
    if (draw != null && t >= end) return; // точка логотипа уже на месте
    final bg = draw == null ? 1.0 : 1 - ((t - (end - 650)) / 300).clamp(0.0, 1.0);
    final fly = draw == null ? 0.0 : Motion.fly.transform(((t - (end - 600)) / 600).clamp(0.0, 1.0));
    canvas
      ..save()
      ..translate(r.left, r.bottom + dy)
      ..scale(scale)
      ..translate(-r.left, -r.bottom);
    if (bg > 0) {
      final rr = RRect.fromRectAndCorners(r,
          topLeft: const Radius.circular(20), topRight: const Radius.circular(20), bottomRight: const Radius.circular(20), bottomLeft: const Radius.circular(5));
      canvas.drawRRect(rr, Paint()..color = p.bubbleIn.withValues(alpha: alpha * bg));
    }
    final target = logo.topLeft + Logo.dot * k;
    for (var i = 0; i < 3; i++) {
      final phase = (t / 1100 + i * .15 / 1.1) % 1;
      final hop = phase < .3 ? phase / .3 : (phase < .6 ? (.6 - phase) / .3 : 0.0);
      final at = Offset(r.left + 16 + 3.5 + i * 12, r.center.dy - 4 * hop * (1 - fly));
      final c = Offset.lerp(at, target, fly)!;
      final radius = ui.lerpDouble(3.5, Logo.dotRadius * k, fly)!;
      final color = Color.lerp(p.text2.withValues(alpha: .5 + .5 * hop), p.text, fly)!;
      canvas.drawCircle(c, radius, Paint()..color = color.withValues(alpha: color.a * alpha));
    }
    canvas.restore();
  }

  void _logo(Canvas canvas, Rect logo, double t) {
    if (s.still) return Logo.paint(canvas, logo, p.text);
    final d = s.drawAt;
    if (d == null) return;
    final pen = Motion.pen(((t - d - _leadMs) / _drawMs).clamp(0.0, 1.0));
    final dotT = (t - d - _leadMs - _drawMs) / _dotMs;
    final dot = dotT <= 0 ? 0.0 : Curves.easeOutBack.transform(dotT.clamp(0.0, 1.0));
    if (pen > 0 || dot > 0) Logo.paint(canvas, logo, p.text, drawn: pen, dotScale: dot);
  }

  @override
  bool shouldRepaint(_IntroPainter old) => old.p != p;
}

/// Первый запуск: переписка, пока грузится приложение, из неё рисуется логотип, снизу кнопки.
/// Следующие запуски: сразу логотип и кнопки.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.firstLaunch, required this.ready, required this.onSeen});

  final bool firstLaunch;
  final Future<void> ready;
  final VoidCallback onSeen;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> with SingleTickerProviderStateMixin {
  final _scene = _Scene();
  late final Ticker _ticker = createTicker((_) => _scene.tick());
  Size _size = Size.zero;
  bool _entry = false, _done = false, _skipped = false, _busy = false;

  Future<void> _sleep(num ms) => Future.delayed(Duration(milliseconds: ms.round()));
  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scene.dispose();
    super.dispose();
  }

  _Bubble _typingBubble() => _Bubble(false, 63, 40, _scene.now, typing: true);

  Future<void> _run() async {
    if (!widget.firstLaunch || _reduce) {
      await widget.ready;
      return _finish();
    }
    _ticker.start();
    var loaded = false;
    unawaited(widget.ready.then((_) => loaded = true));
    await _sleep(350);
    for (var i = 0; mounted && !_skipped && (i < 4 || !loaded); i++) {
      final (out, w, lines) = _pattern[i % _pattern.length];
      final h = lines > 1 ? 62.0 : 40.0;
      if (out) {
        _scene.push(_Bubble(true, w, h, _scene.now));
      } else {
        final typing = _scene.push(_typingBubble());
        await _sleep(_typingMs);
        if (!mounted || _skipped) return;
        _scene.push(_Bubble(false, w, h, _scene.now), replace: typing);
      }
      await _sleep(_messageGapMs);
    }
    if (!mounted || _skipped) return;
    _scene.push(_typingBubble());
    await _sleep(700);
    if (!mounted || _skipped) return;
    _scene.startDraw(_size);
    await _sleep(_leadMs + _drawMs + _dotMs + _holdMs);
    if (mounted && !_skipped) _finish();
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    _scene
      ..bubbles.clear()
      ..drawAt = null
      ..still = true
      ..tick();
    _ticker.stop();
    setState(() => _entry = true);
    widget.onSeen();
  }

  Future<void> _skip() async {
    if (_skipped) return;
    _skipped = true;
    await widget.ready;
    _finish();
  }

  void _guest() {
    if (_busy || !_entry) return;
    Session.enter();
    Navigator.of(context).pushAndRemoveUntil(riseRoute(const HomeScreen()), (_) => false);
  }

  /// Камера пролетает сквозь логотип, и из глубины прилетает окно входа или регистрации.
  Future<void> _enter(bool register) async {
    if (_busy || !_entry) return;
    _busy = true;
    final reduce = _reduce, nav = Navigator.of(context);
    if (!reduce) {
      setState(() => _entry = false);
      _scene.diveAt = _scene.now;
      _ticker.start();
      await _sleep(860);
      if (!mounted) return;
    }
    final closed = nav.push(arriveRoute(AuthScreen(register: register), reduce: reduce));
    await _sleep(reduce ? 0 : 750); // окно уже закрыло вступление — возвращаем логотип на место
    if (!mounted) return;
    _ticker.stop();
    _scene
      ..diveAt = null
      ..tick();
    setState(() => _entry = true);
    await closed;
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        _size = c.biggest;
        return Stack(children: [
          Positioned.fill(
            child: Semantics(label: 'Galinka', image: true, child: CustomPaint(painter: _IntroPainter(_scene, context.pal))),
          ),
          Positioned(
            top: pad.top + 6,
            right: 12,
            child: IgnorePointer(
              ignoring: _done,
              child: AnimatedOpacity(
                opacity: _done || !widget.firstLaunch ? 0 : 1,
                duration: const Duration(milliseconds: 300),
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
        ]);
      }),
    );
  }
}
