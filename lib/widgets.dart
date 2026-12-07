import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'theme.dart';

/// Кнопка чуть проседает под пальцем и пружинит обратно. Нажатие ловит сам ребёнок (InkWell, TextButton):
/// Listener в споре жестов не участвует. С «Уменьшить движение» не проседает.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.scale = .95});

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
  Widget build(BuildContext context) => Press(scale: .86, child: IconButton(tooltip: tooltip, onPressed: onPressed, icon: icon));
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

/// Обычный переход: новый экран поднимается снизу.
Route<T> riseRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 550),
      reverseTransitionDuration: const Duration(milliseconds: 300),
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
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: p.line2)),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / labels.length;
        return Stack(children: [
          AnimatedPositioned(
            left: w * index,
            top: 0,
            bottom: 0,
            width: w,
            duration: const Duration(milliseconds: 500),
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
                            duration: const Duration(milliseconds: 300),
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

/// Уведомление слева внизу: сначала выскакивает кружок с таймером — кольцо убывает, в середине секунды
/// до конца (у простых уведомлений — иконка), затем из него вправо раскрывается плашка с текстом и,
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
      // Короткое — 2 с; длинное — 3 с; с кнопкой — 5 с, чтобы успеть нажать.
      hold: Duration(milliseconds: action != null ? 5000 : text.length > 28 ? 3000 : 2000),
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

  // Кружок выскакивает, плашка раскрывается следом, таймер идёт с самого начала.
  late final _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 360), reverseDuration: const Duration(milliseconds: 160));
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 460), reverseDuration: const Duration(milliseconds: 220));
  late final _clock = AnimationController(vsync: this, duration: widget.hold);
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _pop.forward().whenComplete(() => _closing ? null : _open.forward());
    _clock.forward().whenComplete(close);
  }

  Future<void> close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _clock.stop();
    await _open.reverse();
    if (!mounted) return;
    await _pop.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    _pop.dispose();
    _open.dispose();
    _clock.dispose();
    super.dispose();
  }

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
            animation: Listenable.merge([_pop, _open, _clock]),
            builder: (_, _) {
              final s = _pop.status == AnimationStatus.reverse ? _pop.value : Motion.pop.transform(_pop.value);
              final o = _open.status == AnimationStatus.reverse ? Curves.easeIn.transform(_open.value) : Motion.screen.transform(_open.value);
              final left = (1 - _clock.value) * secs;
              return Opacity(
                opacity: _pop.value.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: .4 + .6 * s,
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
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 8))],
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox.square(
                            dimension: _size - 2,
                            child: CustomPaint(
                              painter: _Ring(1 - _clock.value, track: p.line, color: timed ? p.acc : p.text2),
                              child: Center(
                                child: timed
                                    ? AnimatedSwitcher(
                                        duration: const Duration(milliseconds: 220),
                                        transitionBuilder: (c, a) => FadeTransition(
                                            opacity: a, child: ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(a), child: c)),
                                        child: Text('${left.ceil()}',
                                            key: ValueKey(left.ceil()),
                                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text, fontFeatures: const [ui.FontFeature.tabularFigures()])),
                                      )
                                    : Icon24(widget.icon, size: 18, color: p.text),
                              ),
                            ),
                          ),
                          // Плашка выдвигается из кружка: ширина растёт от нуля, текст проявляется следом.
                          Flexible(
                            child: ClipRect(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: o,
                                child: Opacity(
                                  opacity: Curves.easeIn.transform(o),
                                  child: Padding(
                                    padding: EdgeInsets.only(left: 4, right: timed ? 6 : 18),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      Flexible(
                                        child: Text(widget.text,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text, height: 1.25)),
                                      ),
                                      if (timed) ...[
                                        const SizedBox(width: 10),
                                        GestureDetector(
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
                                      ],
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ]),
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
