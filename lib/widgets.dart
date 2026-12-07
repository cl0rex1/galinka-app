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

/// Уведомление внизу экрана: плашка в цвет панелей с иконкой слева, текстом и, если нужно, кнопкой
/// вроде «Вернуть». На экране всегда одно — новое заменяет старое. Выезжает снизу с пружинкой,
/// уходит растворяясь; касание прячет сразу. [bottom] — отступ над панелью экрана (полем ввода, меню).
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
      // Короткое — 1,8 с; длинное и с кнопкой — дольше, чтобы успеть прочитать и нажать.
      hold: Duration(milliseconds: action != null ? 4000 : text.length > 28 ? 3000 : 1800),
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

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), reverseDuration: const Duration(milliseconds: 180))
    ..forward();
  late final _timer = Timer(widget.hold, close);
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _timer; // запустить отсчёт
  }

  void close() {
    if (_closing || !mounted) return;
    _closing = true;
    _c.reverse().whenComplete(widget.onGone);
  }

  @override
  void dispose() {
    _timer.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, mq = MediaQuery.of(context);
    return Positioned(
      left: 16,
      right: 16,
      bottom: mq.viewInsets.bottom + mq.padding.bottom + widget.bottom,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) {
            final v = _c.status == AnimationStatus.reverse ? _c.value : Motion.pop.transform(_c.value);
            return Opacity(
              opacity: _c.value.clamp(0.0, 1.0),
              child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: Transform.scale(scale: .94 + .06 * v, child: child)),
            );
          },
          // Поверх всего, вне экрана: свой Material, иначе у текста нет стиля и он подчёркнут.
          child: Material(
            type: MaterialType.transparency,
            child: GestureDetector(
            onTap: close,
            child: Semantics(
              liveRegion: true,
              child: Container(
                padding: EdgeInsets.fromLTRB(14, 11, widget.action != null ? 6 : 16, 11),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.line),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 8))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon24(widget.icon, size: 20, color: p.text),
                  const SizedBox(width: 10),
                  Flexible(child: Text(widget.text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text))),
                  if (widget.action != null) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        widget.onAction?.call();
                        close();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
      ),
    );
  }
}
