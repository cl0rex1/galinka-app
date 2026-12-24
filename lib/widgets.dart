import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'prefs.dart';
import 'theme.dart';

/// Кнопка чуть проседает под пальцем и пружинит обратно. Нажатие ловит сам ребёнок (InkWell, TextButton):
/// Listener в споре жестов не участвует. С «Уменьшить движение» не проседает.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.scale = .96});

  final Widget child;
  final double scale;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;

  void _set(bool v) => v != _down ? setState(() => _down = v) : null;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 110 : 340),
        curve: _down ? Curves.easeOut : Motion.pop,
        child: widget.child,
      ),
    );
  }
}

/// Кнопка-иконка с тем же откликом: проседает под пальцем.
class TapIcon extends StatelessWidget {
  const TapIcon({super.key, required this.tooltip, required this.onPressed, required this.icon});

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;

  @override
  Widget build(BuildContext context) => Press(scale: .92, child: IconButton(tooltip: tooltip, onPressed: onPressed, icon: icon));
}

/// Кнопка-капсула. Material берётся только ради фокуса с клавиатуры и семантики, вид наш.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, required this.onTap, this.primary = false});

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(54)),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      backgroundColor: WidgetStatePropertyAll(primary ? p.acc : Colors.transparent),
      foregroundColor: WidgetStatePropertyAll(primary ? p.onAcc : p.text),
      side: WidgetStatePropertyAll(primary ? BorderSide.none : BorderSide(color: p.line2)),
      overlayColor: const WidgetStatePropertyAll(Color(0x14808080)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      splashFactory: NoSplash.splashFactory,
      elevation: const WidgetStatePropertyAll(0),
    );
    return Press(scale: .97, child: TextButton(style: style, onPressed: onTap, child: Text(label)));
  }
}

class QuietButton extends StatelessWidget {
  const QuietButton(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
        scale: .96,
        child: TextButton(
          style: TextButton.styleFrom(foregroundColor: context.pal.text2, textStyle: const TextStyle(fontSize: 15), splashFactory: NoSplash.splashFactory),
          onPressed: onTap,
          child: Text(label),
        ),
      );
}

/// Экран прилетает из глубины: из масштаба 1.3 и размытия.
Route<T> arriveRoute<T>(Widget page, {bool reduce = false}) => PageRouteBuilder<T>(
      transitionDuration: Duration(milliseconds: reduce ? 0 : 700),
      reverseTransitionDuration: Duration(milliseconds: reduce ? 0 : 420),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, _, child) {
        if (reduce) return child;
        final c = CurvedAnimation(parent: animation, curve: Motion.screen, reverseCurve: Curves.easeIn);
        return AnimatedBuilder(
          animation: c,
          child: child,
          builder: (_, child) {
            final v = c.value, blur = 10 * (1 - v);
            Widget w = Transform.scale(scale: 1.3 - .3 * v, child: child);
            if (blur > .05) w = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: w);
            return Opacity(opacity: v.clamp(0.0, 1.0), child: w);
          },
        );
      },
    );

/// Новый экран набегает пузырьками: они надуваются волной от точки [from] (аватар, поле поиска)
/// до дальнего угла, и содержимое видно только внутри них. Назад волна сдувается в ту же точку.
Route<T> foamRoute<T>(Widget page, {required Offset from}) {
  _Foam? foam;
  return PageRouteBuilder<T>(
    transitionDuration: Motion.ms(480),
    reverseTransitionDuration: Motion.ms(340),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (context, a, _, child) {
      final bg = context.pal.bg, size = MediaQuery.sizeOf(context);
      if (foam?.size != size) foam = _Foam(size, from);
      return AnimatedBuilder(
        animation: a,
        child: FadeTransition(opacity: CurvedAnimation(parent: a, curve: const Interval(.5, 1, curve: Curves.easeOut)), child: child),
        builder: (context, child) => ClipPath(
          // Переход закончен — обрезка снята, но дерево то же: страница не теряет состояние.
          clipBehavior: a.value >= 1 ? Clip.none : Clip.antiAlias,
          clipper: _FoamClip(foam!, a.value),
          child: ColoredBox(color: bg, child: child),
        ),
      );
    },
  );
}

/// Раскладка пузырьков: крупные стоят по сетке со сдвигом и вместе закрывают экран без щелей,
/// мелкие выскакивают чуть впереди волны. Их число не зависит от размера экрана.
class _Foam {
  _Foam(this.size, Offset from) {
    final rnd = math.Random(7);
    final cell = math.sqrt(size.width * size.height / 80);
    final cols = (size.width / cell).ceil(), rows = (size.height / cell).ceil();
    final far = [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)]
        .map((c) => (c - from).distance)
        .reduce(math.max);
    void add(Offset at, double r, double lead) {
      final start = ((at - from).distance / far * .64 + rnd.nextDouble() * .06 - lead).clamp(0.0, 1 - _grow);
      bubbles.add((at: at, r: r, start: start));
    }

    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        Offset spot(double k) => Offset((x + .5 + (rnd.nextDouble() - .5) * k) * cell, (y + .5 + (rnd.nextDouble() - .5) * k) * cell);
        // Сдвиг до четверти клетки: до её угла не дальше 1,07 клетки, поэтому радиус от 1,08.
        add(spot(.5), cell * (1.08 + .3 * rnd.nextDouble()), 0);
        add(spot(1), cell * (.16 + .3 * rnd.nextDouble()), .1);
      }
    }
  }

  static const _grow = .3;

  final Size size;
  final bubbles = <({Offset at, double r, double start})>[];

  /// Надутые к моменту [t] пузырьки; каждый чуть перелетает свой размер и оседает.
  Iterable<({Offset at, double r})> at(double t) sync* {
    for (final b in bubbles) {
      final k = (t - b.start) / _grow;
      if (k > 0) yield (at: b.at, r: b.r * Curves.easeOutBack.transform(math.min(k, 1)));
    }
  }
}

class _FoamClip extends CustomClipper<Path> {
  const _FoamClip(this.foam, this.t);

  final _Foam foam;
  final double t;

  @override
  Path getClip(Size size) {
    final path = Path();
    if (t >= 1) return path..addRect(Offset.zero & size);
    for (final b in foam.at(t)) {
      path.addOval(Rect.fromCircle(center: b.at, radius: b.r));
    }
    return path;
  }

  @override
  bool shouldReclip(_FoamClip old) => old.t != t || old.foam != foam;
}

/// Обычный переход: новый экран поднимается снизу.
Route<T> riseRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: Duration(milliseconds: Prefs.i.still ? 0 : 550),
      reverseTransitionDuration: Duration(milliseconds: Prefs.i.still ? 0 : 300),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, _, child) {
        final c = CurvedAnimation(parent: animation, curve: Motion.screen);
        return FadeTransition(
          opacity: c,
          child: SlideTransition(position: Tween(begin: const Offset(0, .02), end: Offset.zero).animate(c), child: child),
        );
      },
    );

/// Переключатель с бегунком, который едет под подписями. Отдаёт и точку нажатия — от неё раскрывается тема.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final void Function(int index, Offset tap) onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    // Сегмент нажимается во всю высоту 48; бегунок отступает от рамки на 4.
    return Container(
      height: 48,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line2)),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / labels.length;
        return Stack(children: [
          AnimatedPositioned(
            left: w * index + 4,
            top: 4,
            bottom: 4,
            width: w - 8,
            duration: Motion.ms(500),
            curve: Motion.screen,
            child: DecoratedBox(decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(18))),
          ),
          // Прозрачный Material — чтобы рамка фокуса с клавиатуры рисовалась поверх бегунка.
          Material(
            type: MaterialType.transparency,
            child: Row(children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: Semantics(
                    selected: i == index,
                    child: Builder(builder: (context) {
                      Offset? tap;
                      // С клавиатуры точки нажатия нет — тема раскрывается из середины сегмента.
                      Offset center() {
                        final box = context.findRenderObject()! as RenderBox;
                        return box.localToGlobal(box.size.center(Offset.zero));
                      }

                      return InkWell(
                        customBorder: const StadiumBorder(),
                        focusColor: p.acc.withValues(alpha: .35),
                        hoverColor: Colors.transparent,
                        onTapUp: (d) => tap = d.globalPosition,
                        onTap: () => onChanged(i, tap ?? center()),
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: Motion.medium,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: i == index ? p.bg : p.text2),
                            child: Text(labels[i]),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
            ]),
          ),
        ]);
      }),
    );
  }
}

/// Уведомление слева внизу: за секунду выскакивает кружок, его кольцо-таймер заряжается, в середине секунды
/// до конца (у простых уведомлений — иконка), и из него вправо раскрывается плашка с текстом и,
/// если нужно, кнопкой вроде «Вернуть». Уходит в обратном порядке: плашка сворачивается в кружок, кружок
/// сжимается. На экране всегда одно — новое заменяет старое; касание прячет сразу.
/// [bottom] — отступ над панелью экрана (полем ввода, меню).
void showToast(BuildContext context, String text, {required String icon, String? action, VoidCallback? onAction, double bottom = 24}) {
  hideToast();
  final overlay = Overlay.of(context, rootOverlay: true);
  final key = GlobalKey<_ToastState>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      key: key,
      text: text,
      icon: icon,
      action: action,
      onAction: onAction,
      bottom: bottom,
      // Отсчёт после секунды появления: с кнопкой — 5 с (всего 6), длинное — 2,5 с, короткое — 1,5 с.
      hold: Duration(milliseconds: action != null ? 5000 : text.length > 28 ? 2500 : 1500),
      onGone: () {
        if (_toast?.$1 == entry) _toast = null;
        entry.remove();
      },
    ),
  );
  _toast = (entry, key);
  overlay.insert(entry);
}

/// Спрятать уведомление, если оно есть: например, перед переходом на другой экран.
void hideToast() => _toast?.$2.currentState?.close();

(OverlayEntry, GlobalKey<_ToastState>)? _toast;

class _Toast extends StatefulWidget {
  const _Toast({super.key, required this.text, required this.icon, required this.hold, required this.bottom, required this.onGone, this.action, this.onAction});

  final String text, icon;
  final String? action;
  final VoidCallback? onAction;
  final Duration hold;
  final double bottom;
  final VoidCallback onGone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with TickerProviderStateMixin {
  static const _size = 48.0;

  // Появление — ровно секунда: кружок, кольцо заряжается, плашка раскрывается, кнопка выскакивает.
  // После него идёт отсчёт. Уход — сначала гаснет текст, плашка втягивается в кружок, кружок падает и тает.
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  late final _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final _clock = AnimationController(vsync: this, duration: widget.hold);
  bool _closing = false;

  static const _spring = Cubic(.3, 1.3, .5, 1); // раскрытие плашки с лёгким перелётом

  @override
  void initState() {
    super.initState();
    // «Меньше анимации»: уведомление сразу на месте, отсчёт идёт как обычно.
    if (Prefs.i.still) _in.value = 1;
    _in.forward().whenComplete(() {
      if (!_closing) _clock.forward().whenComplete(close);
    });
  }

  Future<void> close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _in.stop();
    _clock.stop();
    if (!Prefs.i.still) await _out.forward();
    widget.onGone();
  }

  @override
  void dispose() {
    _in.dispose();
    _out.dispose();
    _clock.dispose();
    super.dispose();
  }

  /// Доля [c] на отрезке [a, b] с кривой.
  static double _seg(double v, double a, double b, [Curve c = Curves.linear]) => c.transform(((v - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final p = context.pal, mq = MediaQuery.of(context), timed = widget.action != null;
    final secs = widget.hold.inMilliseconds / 1000;
    return Positioned(
      left: 16,
      right: 16,
      bottom: mq.viewInsets.bottom + mq.padding.bottom + widget.bottom,
      child: Align(
        alignment: Alignment.bottomLeft,
        // Поверх всего, вне экрана: свой Material, иначе у текста нет стиля и он подчёркнут.
        child: Material(
          type: MaterialType.transparency,
          child: AnimatedBuilder(
            animation: Listenable.merge([_in, _out, _clock]),
            builder: (_, _) {
              final i = _in.value, o = _out.value;
              // Кружок: выпрыгивает снизу с пружинкой; на уходе сжимается, опускается и тает.
              final pop = _seg(i, 0, .4, Motion.pop), gone = _seg(o, .55, 1, Curves.easeInCubic);
              final circleScale = (.3 + .7 * pop) * (1 - .55 * gone);
              final circleY = 28 * (1 - pop) + 14 * gone;
              final alpha = _seg(i, 0, .18) * (1 - gone);
              // Кольцо сперва заряжается до полного, потом убывает отсчётом.
              final charge = _seg(i, .08, .55, Curves.easeOutCubic);
              final ring = charge * (1 - _clock.value);
              final digit = _seg(i, .32, .55, Curves.easeOutBack);
              // Плашка: раскрывается с перелётом, на уходе втягивается обратно.
              final width = _seg(i, .3, .88, _spring) * (1 - _seg(o, .12, .6, Curves.easeInCubic));
              final text = _seg(i, .45, .9, Curves.easeOut) * (1 - _seg(o, 0, .3));
              final btn = _seg(i, .66, 1, Motion.pop) * (1 - _seg(o, 0, .25));
              final left = math.max(1, ((1 - _clock.value) * secs).ceil()); // на уходе не показывает «0»
              return Opacity(
                opacity: alpha,
                child: Transform.translate(
                  offset: Offset(0, circleY),
                  child: Transform.scale(
                    scale: circleScale,
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: close,
                      child: Semantics(
                        liveRegion: true,
                        label: widget.text,
                        child: Container(
                          height: _size,
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(_size / 2),
                            border: Border.all(color: p.line),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35 * pop), blurRadius: 24, offset: const Offset(0, 8))],
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            SizedBox.square(
                              dimension: _size - 2,
                              child: CustomPaint(
                                painter: _Ring(ring, track: p.line, color: timed ? p.acc : p.text2),
                                child: Center(
                                  child: Opacity(
                                    opacity: digit.clamp(0.0, 1.0),
                                    child: Transform.scale(
                                      scale: .5 + .5 * digit,
                                      child: timed
                                          ? AnimatedSwitcher(
                                              duration: Motion.medium,
                                              // Старая цифра уходит вверх, новая поднимается снизу.
                                              transitionBuilder: (c, a) => FadeTransition(
                                                opacity: a,
                                                child: SlideTransition(
                                                  position: Tween(
                                                    begin: Offset(0, c.key == ValueKey(left) ? .5 : -.5),
                                                    end: Offset.zero,
                                                  ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                                                  child: c,
                                                ),
                                              ),
                                              child: Text('$left',
                                                  key: ValueKey(left),
                                                  style: TextStyle(
                                                      fontSize: 15, fontWeight: FontWeight.w700, color: p.text, fontFeatures: const [ui.FontFeature.tabularFigures()])),
                                            )
                                          : Icon24(widget.icon, size: 18, color: p.text),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Flexible(
                              child: ClipRect(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: width,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: 4, right: timed ? 6 : 18),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      Flexible(
                                        child: Opacity(
                                          opacity: text.clamp(0.0, 1.0),
                                          child: Transform.translate(
                                            offset: Offset(-10 * (1 - text), 0),
                                            child: Text(widget.text,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text, height: 1.25)),
                                          ),
                                        ),
                                      ),
                                      if (timed) ...[
                                        const SizedBox(width: 10),
                                        Opacity(
                                          opacity: btn.clamp(0.0, 1.0),
                                          child: Transform.scale(
                                            scale: .6 + .4 * btn,
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () {
                                                widget.onAction?.call();
                                                close();
                                              },
                                              child: Container(
                                                height: 36,
                                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(color: p.acc.withValues(alpha: .16), borderRadius: BorderRadius.circular(18)),
                                                child: Text(widget.action!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.acc)),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Кольцо таймера: тонкая дорожка и дуга оставшегося времени, убывает по часовой стрелке от верха.
class _Ring extends CustomPainter {
  _Ring(this.left, {required this.track, required this.color});

  final double left;
  final Color track, color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 7);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 6.2832, false, pen..color = track);
    if (left > 0) canvas.drawArc(r, -1.5708, -6.2832 * left, false, pen..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.left != left || old.color != color || old.track != track;
}

/// Стекло в духе iOS 26: то, что под панелью, размыто и чуть насыщеннее, сверху светлая кромка и блик.
/// Панель лежит поверх ленты, и лента уходит под неё при прокрутке.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = BorderRadius.zero, this.rim = true, this.thick = false});

  final Widget child;
  final BorderRadius radius;

  /// Плотное стекло для шторок: в них много текста, фон должен только угадываться.
  final bool thick;

  /// Кромка по краю; у шапки и нижней панели на всю ширину её заменяет тонкая линия.
  final bool rim;

  // Насыщенность ×1.5: цвета под стеклом не выцветают в серое.
  static const _saturate = ui.ColorFilter.matrix([
    1.393, -0.357, -0.036, 0, 0, //
    -0.107, 1.143, -0.036, 0, 0,
    -0.107, -0.357, 1.464, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, dark = p.brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ui.ImageFilter.compose(outer: _saturate, inner: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24)),
        child: CustomPaint(
          foregroundPainter: rim ? _Rim(radius, dark) : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(p.surface, Colors.white, dark ? .04 : 0)!.withValues(alpha: thick ? (dark ? .80 : .76) : (dark ? .48 : .42)),
                  p.surface.withValues(alpha: thick ? (dark ? .88 : .84) : (dark ? .58 : .52)),
                ],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Rim extends CustomPainter {
  _Rim(this.radius, this.dark);

  final BorderRadius radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size, w = dark ? .22 : .9;
    canvas.drawRRect(
      radius.toRRect(rect).deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: w), Colors.white.withValues(alpha: w * .15), Colors.white.withValues(alpha: w * .45)],
          stops: const [0, .55, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.radius != radius || old.dark != dark;
}

/// Сообщает высоту ребёнка после раскладки — по ней лента оставляет место под стеклянными панелями.
class Measured extends SingleChildRenderObjectWidget {
  const Measured({super.key, required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, RenderMeasured renderObject) => renderObject.onHeight = onHeight;
}

class RenderMeasured extends RenderProxyBox {
  RenderMeasured(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h == _last) return;
    _last = h;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(h));
  }
}

/// Шторка из стекла: экран под ней размыт. Ручку рисует сама, внутри стекла.
Future<T?> showGlassSheet<T>(BuildContext context, {required WidgetBuilder builder, bool handle = false, bool scroll = false, bool safe = false}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: scroll,
      useSafeArea: safe,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (sheet) {
        final p = sheet.pal, child = builder(sheet);
        return Glass(
          thick: true,
          radius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: !handle
              ? child
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Container(width: 36, height: 5, decoration: BoxDecoration(color: p.text2.withValues(alpha: .4), borderRadius: BorderRadius.circular(3))),
                  ),
                  Flexible(child: child),
                ]),
        );
      },
    );

/// Подтверждение опасного действия в шторке: заголовок, что случится, красная кнопка и «Отмена».
Future<void> confirm(BuildContext context, {required String title, required String text, required String action, required VoidCallback onYes}) async {
  final p = context.pal;
  final yes = await showGlassSheet<bool>(context, builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 15, height: 1.4, color: p.text2)),
          const SizedBox(height: 22),
          Press(
            scale: .97,
            child: TextButton(
              onPressed: () => Navigator.of(sheet).pop(true),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
                backgroundColor: danger.withValues(alpha: .14),
                foregroundColor: danger,
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                splashFactory: NoSplash.splashFactory,
              ),
              child: Text(action),
            ),
          ),
          const SizedBox(height: 6),
          Pill('Отмена', onTap: () => Navigator.of(sheet).pop(false)),
        ]),
      ),
    ),
  );
  if (yes ?? false) onYes();
}

/// Выбор в шторке: [items] — значение и подпись; [now] отмечен галочкой, [red] — опасный. null — передумали.
Future<T?> choose<T>(BuildContext context, String title, List<(T, String)> items, {T? now, T? red}) {
  final p = context.pal;
  return showGlassSheet<T>(context, handle: true, scroll: true, builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
          ),
          for (final (value, label) in items)
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                highlightColor: p.text.withValues(alpha: .07),
                onTap: () => Navigator.of(sheet).pop(value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(children: [
                    Expanded(child: Text(label, style: TextStyle(fontSize: 16, color: value == red ? danger : p.text))),
                    if (value == now) Icon24(Ic.check, size: 20, color: p.acc, stroke: 2.2),
                  ]),
                ),
              ),
            ),
          const SizedBox(height: 8),
        ]),
      ));
}

/// Одна строка текста в шторке: название группы, ссылка. null — передумали или ничего не ввели.
Future<String?> askText(BuildContext context, String title, {String text = '', String hint = '', int max = 70, required String action}) async {
  final p = context.pal, input = TextEditingController(text: text)..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
  final got = await showGlassSheet<String>(context, handle: true, scroll: true, builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
              const SizedBox(height: 8),
              // Material — полю нужен предок со стилем, шторка у нас стеклянная.
              Material(
                type: MaterialType.transparency,
                child: TextField(
                  controller: input,
                  autofocus: true,
                  maxLength: max,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (v) => Navigator.of(sheet).pop(v),
                  style: TextStyle(fontSize: 17, color: p.text),
                  cursorColor: p.text,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: hint,
                    hintStyle: TextStyle(color: p.placeholder),
                    enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.line2)),
                    focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.text)),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Pill(action, primary: true, onTap: () => Navigator.of(sheet).pop(input.text)),
            ]),
          ),
        ),
      ));
  // Поле доживает до конца закрытия шторки.
  Future<void>.delayed(const Duration(seconds: 1), input.dispose);
  final v = got?.trim() ?? '';
  return v.isEmpty ? null : v;
}
