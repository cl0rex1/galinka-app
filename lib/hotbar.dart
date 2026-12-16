import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// Нижнее меню: капсула из круглых кнопок разделов, выбранный растянут в залитую «таблетку»,
/// справа отдельный круг действия. При открытии чата капсула перетекает в поле ввода,
/// круг — в кнопку микрофона (см. [MorphHero]).
class Hotbar extends StatelessWidget {
  const Hotbar({super.key, required this.index, required this.onTab, required this.onSettings, this.action});

  final int index;
  final ValueChanged<int> onTab;
  final VoidCallback onSettings;

  /// Круг справа: иконка, подпись для чтения с экрана, нажатие. Нет — капсула на всю ширину.
  final ({String icon, String label, VoidCallback onTap})? action;

  static const height = 60.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final a = action;
          return Row(children: [
            Expanded(
              child: MorphHero.bar(
                tag: MorphHero.field,
                ghost: _Tabs(index: index, onTab: onTab, onSettings: onSettings, fade: false),
                child: _Shell(radius: height / 2, child: _Tabs(index: index, onTab: onTab, onSettings: onSettings)),
              ),
            ),
            if (a != null) ...[
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: a.label,
                child: GestureDetector(
                  onTap: a.onTap,
                  child: Press(
                    scale: .9,
                    child: MorphHero.bar(
                      tag: MorphHero.action,
                      ghost: Icon24(a.icon, color: context.pal.text),
                      child: _Shell(
                        radius: height / 2,
                        child: SizedBox.square(dimension: height, child: Center(child: Icon24(a.icon, color: context.pal.text))),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ]);
        },
      );
}

/// Подложка меню: стекло или плотная поверхность — по настройке.
class _Shell extends StatelessWidget {
  const _Shell({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, r = BorderRadius.circular(radius);
    final shadow = [BoxShadow(color: Colors.black.withValues(alpha: .22), blurRadius: 28, offset: const Offset(0, 10))];
    return Prefs.i.barGlass
        ? DecoratedBox(decoration: BoxDecoration(borderRadius: r, boxShadow: shadow), child: Glass(radius: r, child: child))
        : DecoratedBox(
            decoration: BoxDecoration(color: p.surface, borderRadius: r, border: Border.all(color: p.line), boxShadow: shadow),
            child: child,
          );
  }
}

/// Заливка выбранного раздела и цвет иконки на ней.
({Decoration fill, Color fg}) _fill(Palette p, double radius) {
  final r = BorderRadius.circular(radius);
  return switch (Prefs.i.barFill) {
    'contrast' => (fill: BoxDecoration(color: p.text, borderRadius: r), fg: p.bg),
    'gradient' => (
        fill: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(colors: [p.acc, _turn(p.acc, 50)], begin: Alignment.centerLeft, end: Alignment.centerRight),
        ),
        fg: p.onAcc,
      ),
    _ => (fill: BoxDecoration(color: p.acc, borderRadius: r), fg: p.onAcc),
  };
}

/// Тот же цвет с повёрнутым тоном: у серого акцента «Галинки» градиент остаётся серым.
Color _turn(Color c, double deg) {
  final h = HSLColor.fromColor(c);
  return h.withHue((h.hue + deg) % 360).toColor();
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.index, required this.onTab, required this.onSettings, this.fade = true});

  final int index;
  final ValueChanged<int> onTab;
  final VoidCallback onSettings;

  /// Подпись проявляется при смене раздела; в полёте перетекания — сразу на месте.
  final bool fade;

  static const _pad = 6.0, _dot = Hotbar.height - 2 * _pad, _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, labels = Prefs.i.barLabels, f = _fill(p, _dot / 2);
    final tabs = [(Ic.chats, 'Чаты'), (Ic.user, 'Контакты'), (Ic.gear, 'Настройки')];
    return SizedBox(
      height: Hotbar.height,
      child: LayoutBuilder(builder: (context, box) {
        // Невыбранные — круги, выбранный забирает остаток ширины.
        final wide = box.maxWidth - 2 * _pad - (tabs.length - 1) * (_dot + _gap);
        double left(int i) => _pad + i * (_dot + _gap) + (index < i ? wide - _dot : 0);
        double width(int i) => i == index ? wide : _dot;
        final dur = Motion.ms(420);
        return Stack(children: [
          AnimatedPositioned(
            duration: dur,
            curve: Motion.screen,
            left: left(index),
            width: wide,
            top: _pad,
            height: _dot,
            child: DecoratedBox(decoration: f.fill),
          ),
          for (final (i, (icon, label)) in tabs.indexed)
            AnimatedPositioned(
              duration: dur,
              curve: Motion.screen,
              left: left(i),
              width: width(i),
              top: _pad,
              height: _dot,
              child: Semantics(
                button: true,
                selected: i == index,
                label: label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Haptic.selectionClick();
                    i == 2 ? onSettings() : onTab(i);
                  },
                  child: Press(
                    scale: .9,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: i == index ? null : p.text.withValues(alpha: .06),
                        shape: BoxShape.circle,
                      ),
                      // Подпись проявляется, пока «таблетка» растягивается; лишнее обрезается.
                      child: ClipRect(
                        child: OverflowBox(
                          minWidth: 0,
                          maxWidth: double.infinity,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon24(icon, color: i == index ? f.fg : p.text2, stroke: i == index ? 2.1 : 1.8),
                            if (i == index && labels)
                              TweenAnimationBuilder<double>(
                                key: ValueKey(index),
                                tween: Tween(begin: fade ? 0 : 1, end: 1),
                                duration: dur,
                                curve: Motion.screen,
                                builder: (_, v, child) => Opacity(opacity: v, child: child),
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: f.fg)),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      }),
    );
  }
}

/// Перетекание меню в нижнюю панель чата и обратно. Обе стороны оборачивают свою часть одним тегом:
/// меню — [MorphHero.bar], чат — [MorphHero.chat]. [ghost] — содержимое без подложки: в полёте
/// подложка рисуется общая, а содержимое одной стороны растворяется в содержимое другой.
class MorphHero extends StatelessWidget {
  const MorphHero.bar({super.key, required this.tag, required this.ghost, required this.child}) : isBar = true;
  const MorphHero.chat({super.key, required this.tag, required this.ghost, required this.child}) : isBar = false;

  static const field = 'morph-field', action = 'morph-action';

  final String tag;
  final bool isBar;
  final Widget ghost, child;

  @override
  Widget build(BuildContext context) => Hero(
        tag: tag,
        transitionOnUserGestures: true,
        createRectTween: (a, b) => RectTween(begin: a, end: b),
        flightShuttleBuilder: _flight,
        child: _Side(this),
      );

  static Widget _flight(BuildContext _, Animation<double> a, HeroFlightDirection d, BuildContext from, BuildContext to) {
    final f = ((from.widget as Hero).child as _Side).m, g = ((to.widget as Hero).child as _Side).m;
    // Из чата в чат (пересылка) — обычный полёт без перетекания.
    if (f.isBar == g.isBar) return g.child;
    final bar = f.isBar ? f : g, chat = f.isBar ? g : f;
    final barSize = ((f.isBar ? from : to).findRenderObject() as RenderBox?)?.size ?? Size.zero;
    final p = from.pal, glass = Prefs.i.barGlass, round = bar.tag == field;
    // Анимация маршрута чата: 0 — меню, 1 — панель чата; и при открытии, и при возврате.
    final t = CurvedAnimation(parent: a, curve: Curves.fastOutSlowIn);
    return AnimatedBuilder(
      animation: t,
      builder: (context, _) {
        final v = t.value, out = (1 - v * 2.5).clamp(0.0, 1.0), inn = ((v - .4) / .6).clamp(0.0, 1.0);
        final r = BorderRadius.circular(round ? lerpDouble(Hotbar.height / 2, 22, v)! : 999);
        final under = round ? p.bubbleIn : p.acc;
        return Material(
          type: MaterialType.transparency,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .22 * (1 - v)), blurRadius: 28, offset: const Offset(0, 10))],
            ),
            child: ClipRRect(
              borderRadius: r,
              child: Stack(fit: StackFit.expand, children: [
                if (glass) Opacity(opacity: 1 - v, child: Glass(radius: r, child: const SizedBox.expand())),
                DecoratedBox(decoration: BoxDecoration(color: glass ? under.withValues(alpha: v) : Color.lerp(p.surface, under, v))),
                if (out > 0)
                  Opacity(
                    opacity: out,
                    child: OverflowBox(minWidth: barSize.width, maxWidth: barSize.width, minHeight: barSize.height, maxHeight: barSize.height, child: Center(child: bar.ghost)),
                  ),
                if (inn > 0) Opacity(opacity: inn, child: chat.ghost),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _Side extends StatelessWidget {
  const _Side(this.m);
  final MorphHero m;

  @override
  Widget build(BuildContext context) => m.child;
}
