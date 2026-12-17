import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// Нижнее меню: компактная капсула по размеру иконок, выбранный раздел — «таблетка», которая
/// раскрывается под подпись; рядом отдельный круг действия. При открытии чата капсула перетекает
/// в поле ввода, круг — в кнопку микрофона (см. [MorphHero]).
class Hotbar extends StatelessWidget {
  const Hotbar({super.key, required this.index, required this.onTab, this.action});

  final int index;
  final ValueChanged<int> onTab;

  /// Круг справа: иконка, подпись для чтения с экрана, нажатие. Нет — только капсула.
  final ({String icon, String label, void Function(Offset at) onTap})? action;

  static const height = 56.0;

  @override
  Widget build(BuildContext context) {
    final a = action, p = context.pal;
    return Center(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        MorphHero.bar(
          tag: MorphHero.field,
          ghost: _Tabs(index: index, onTab: onTab),
          child: BarShell(child: _Tabs(index: index, onTab: onTab)),
        ),
        if (a != null) ...[
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: a.label,
            excludeSemantics: true,
            child: GestureDetector(
              onTapUp: (d) => a.onTap(d.globalPosition),
              child: Press(
                scale: .94,
                child: MorphHero.bar(
                  tag: MorphHero.action,
                  ghost: Icon24(a.icon, size: 22, color: p.text),
                  child: BarShell(
                    child: SizedBox.square(dimension: height, child: Center(child: Icon24(a.icon, size: 22, color: p.text))),
                  ),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Тень парящего меню: в светлой теме мягкая, в тёмной её не видно — там край держит тонкая линия.
List<BoxShadow> barShadow(Palette p, [double k = 1]) => p.brightness == Brightness.dark
    ? const []
    : [BoxShadow(color: Colors.black.withValues(alpha: .08 * k), blurRadius: 24, offset: const Offset(0, 8))];

/// Подложка меню и парящих частей панели чата: стекло или плотная поверхность с тонкой линией
/// по краю — по настройке.
class BarShell extends StatelessWidget {
  const BarShell({super.key, required this.child, this.radius = Hotbar.height / 2});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, r = BorderRadius.circular(radius);
    return Prefs.i.barGlass
        ? DecoratedBox(decoration: BoxDecoration(borderRadius: r, boxShadow: barShadow(p)), child: Glass(radius: r, child: child))
        : DecoratedBox(
            decoration: BoxDecoration(color: p.surface, borderRadius: r, border: Border.all(color: p.line), boxShadow: barShadow(p)),
            child: child,
          );
  }
}

/// Заливка выбранного раздела и цвет иконки на ней.
({BoxDecoration fill, Color fg}) _fill(Palette p, BorderRadius r) => switch (Prefs.i.barFill) {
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

/// Тот же цвет с повёрнутым тоном: у серого акцента «Галинки» градиент остаётся серым.
Color _turn(Color c, double deg) {
  final h = HSLColor.fromColor(c);
  return h.withHue((h.hue + deg) % 360).toColor();
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.index, required this.onTab});

  final int index;
  final ValueChanged<int> onTab;

  static const _pad = 6.0, _dot = Hotbar.height - 2 * _pad, _slot = 52.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, labels = Prefs.i.barLabels, r = BorderRadius.circular(_dot / 2), f = _fill(p, r);
    final tabs = [(Ic.chats, 'Чаты'), (Ic.user, 'Контакты'), (Ic.gear, 'Настройки')];
    final dur = Motion.long;
    const style = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
    // Ширины считаются заранее: одна «таблетка» едет под выбранный раздел и растягивается под его подпись.
    // Таблетка без подписи — круг 44, а место под палец у каждой вкладки 52 в ширину и вся высота меню.
    double pill(int i) {
      if (i != index || !labels) return _dot;
      final t = TextPainter(text: TextSpan(text: tabs[i].$2, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))..layout();
      return 14 + 22 + 8 + t.width + 14;
    }

    double slot(int i) => i == index && labels ? pill(i) : _slot;
    final widths = [for (var i = 0; i < tabs.length; i++) slot(i)];
    final left = widths.take(index).fold(0.0, (a, b) => a + b) + (widths[index] - pill(index)) / 2;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _pad),
      // Ширина всей капсулы тоже едет: подписи разной длины, и без этого меню дёргается при смене раздела.
      child: AnimatedContainer(
        duration: dur,
        curve: Motion.screen,
        height: Hotbar.height,
        width: widths.fold<double>(0, (a, b) => a + b),
        child: Stack(children: [
          AnimatedPositioned(
            duration: dur,
            curve: Motion.screen,
            left: left,
            top: _pad,
            bottom: _pad,
            width: pill(index),
            child: DecoratedBox(decoration: f.fill),
          ),
          Row(children: [
            for (final (i, (icon, label)) in tabs.indexed)
              Semantics(
                button: true,
                selected: i == index,
                label: label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Haptic.selectionClick();
                    onTab(i);
                  },
                  child: Press(
                    scale: .94,
                    child: AnimatedContainer(
                      duration: dur,
                      curve: Motion.screen,
                      width: widths[i],
                      height: Hotbar.height,
                      // Содержимое прижато влево и обрезается справа: подпись уходящего раздела гаснет,
                      // пока он сжимается, а не пропадает в первый же кадр.
                      padding: EdgeInsets.only(left: i == index && labels ? 14 : (_slot - 22) / 2),
                      child: ClipRect(
                        child: OverflowBox(
                          maxWidth: double.infinity,
                          alignment: Alignment.centerLeft,
                          child: TweenAnimationBuilder<Color?>(
                            tween: ColorTween(end: i == index ? f.fg : p.text2),
                            duration: Motion.short,
                            builder: (_, c, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon24(icon, size: 22, color: c, stroke: i == index ? 2 : 1.8),
                              if (labels)
                                AnimatedOpacity(
                                  opacity: i == index ? 1 : 0,
                                  duration: i == index ? dur : Motion.ms(90),
                                  curve: i == index ? const Interval(.45, 1, curve: Curves.easeOut) : Curves.easeOut,
                                  child: Padding(padding: const EdgeInsets.only(left: 8), child: Text(label, style: style.copyWith(color: c))),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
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
        final r = BorderRadius.circular(round ? lerpDouble(Hotbar.height / 2, 24, v)! : 999);
        // Поле ввода в той же подложке, что и меню, — меняется только форма; круг заливается акцентом.
        final fill = round ? 0.0 : v;
        return Material(
          type: MaterialType.transparency,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              boxShadow: barShadow(p, round ? 1 : 1 - v),
            ),
            child: ClipRRect(
              borderRadius: r,
              child: Stack(fit: StackFit.expand, children: [
                if (glass) Opacity(opacity: 1 - fill, child: Glass(radius: r, child: const SizedBox.expand())),
                DecoratedBox(decoration: BoxDecoration(color: glass ? p.acc.withValues(alpha: fill) : Color.lerp(p.surface, p.acc, fill))),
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
