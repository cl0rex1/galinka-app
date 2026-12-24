import 'dart:math' as math;
import 'dart:ui' as ui;


import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

const reactions = ['❤️', '👍', '😂', '😮', '😢', '🔥'];

/// Меню сообщения: фон размывается, копия пузыря отъезжает так, чтобы сверху встали реакции, снизу — действия.
/// Возвращает эмодзи реакции или одно из действий: reply, copy, edit, forward, save, pin, select, delete,
/// more (весь выбор реакций), details (кто прочитал). Пункты разбиты на группы: ответ и текст, куда отправить, удаление — отдельно и красным.
/// Высокий пузырь обрезается снизу с растворением, чтобы меню всегда помещалось на экране.
PopupRoute<String> messageMenuRoute({
  required Rect rect,
  required Widget bubble,
  required bool out,
  required double inset,
  required bool pinned,
  required String info,
  bool details = false,
  bool pin = true,
  bool copy = true,
  bool edit = false,
  bool save = false,
  String? reaction,
}) =>
    _MenuRoute(
      (animation) => _Menu(
          animation: animation, rect: rect, bubble: bubble, out: out, inset: inset, pinned: pinned, info: info, details: details, pin: pin, copy: copy, edit: edit, save: save, reaction: reaction),
    );

/// Всплывающий маршрут, а не страница: экран переписки под меню не уезжает, только размывается.
class _MenuRoute extends PopupRoute<String> {
  _MenuRoute(this.builder);

  final Widget Function(Animation<double>) builder;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => false; // фон закрывает меню сам — под ним размытие
  @override
  String? get barrierLabel => null;
  @override
  Duration get transitionDuration => Duration(milliseconds: Prefs.i.still ? 0 : 420);
  @override
  Duration get reverseTransitionDuration => Duration(milliseconds: Prefs.i.still ? 0 : 240);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      Material(type: MaterialType.transparency, child: builder(animation));
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.animation,
    required this.rect,
    required this.bubble,
    required this.out,
    required this.inset,
    required this.pinned,
    required this.info,
    required this.details,
    required this.pin,
    required this.copy,
    required this.edit,
    required this.save,
    this.reaction,
  });

  final Animation<double> animation;
  final Rect rect;
  final Widget bubble;
  final bool out, pinned, copy, edit, save;

  /// Строка внизу открывает, кто прочитал и что было до правки; [pin] — закреплять разрешено.
  final bool details, pin;
  final double inset;
  final String info;
  final String? reaction;

  static const _barH = 52.0, _gap = 8.0, _itemH = 46.0, _infoH = 34.0, _groupGap = 7.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, mq = MediaQuery.of(context), size = mq.size;
    final groups = [
      [
        ('reply', Ic.reply, 'Ответить'),
        if (copy) ('copy', Ic.copy, 'Копировать'),
        if (edit) ('edit', Ic.pen, 'Изменить'),
      ],
      [
        ('forward', Ic.forward, 'Переслать'),
        if (save) ('save', Ic.bookmark, 'В Избранное'),
        if (pin) ('pin', Ic.pin, pinned ? 'Открепить' : 'Закрепить'),
        ('select', Ic.select, 'Выбрать'),
      ],
      [('delete', Ic.trash, 'Удалить')],
    ];
    final count = groups.fold(0, (n, g) => n + g.length);
    final menuH = count * _itemH + (groups.length - 1) * _groupGap + (details ? _itemH : _infoH);
    // Пузырь сдвигается ровно настолько, чтобы реакции и меню влезли в экран; не влезает — обрезается снизу.
    final minTop = mq.padding.top + 12 + _barH + _gap;
    final room = size.height - mq.padding.bottom - 12 - menuH - _gap - minTop;
    final h = math.min(rect.height, math.max(room, 60.0)), clipped = h < rect.height;
    final maxTop = minTop + room - h;
    final top = rect.top.clamp(minTop, math.max(minTop, maxTop));
    final curved = CurvedAnimation(parent: animation, curve: Motion.screen, reverseCurve: Curves.easeIn);
    final left = out ? null : rect.left + inset, right = out ? size.width - rect.right : null;
    final nav = Navigator.of(context);
    void pop([String? pick]) {
      if (pick != null) Haptic.selectionClick();
      nav.pop(pick);
    }

    // Пункты появляются по очереди сверху вниз, уходят все разом.
    double stagger(int i) => animation.status == AnimationStatus.reverse
        ? curved.value
        : Motion.screen.transform(((animation.value - .12 - i * .06) / .55).clamp(0.0, 1.0));

    return AnimatedBuilder(
      animation: curved,
      builder: (context, _) {
        final t = curved.value, y = ui.lerpDouble(rect.top, top, t)!, bh = ui.lerpDouble(rect.height, h, t)!;
        // Пузырь чуть приподнимается в пути и садится на место.
        final lift = 1 + .035 * math.sin(math.pi * t.clamp(0.0, 1.0));
        // Реакции выскакивают по очереди слева направо.
        double popAt(int i) => Motion.pop.transform(((animation.value - i * .05) / .6).clamp(0.0, 1.0));
        Widget grow(Alignment from, Widget child) =>
            Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.scale(scale: .85 + .15 * t, alignment: from, child: child));
        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: pop,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14 * t, sigmaY: 14 * t),
                child: ColoredBox(color: Colors.black.withValues(alpha: .35 * t)),
              ),
            ),
          ),
          Positioned(
            left: rect.left,
            width: rect.width,
            top: y,
            height: bh,
            child: IgnorePointer(
              child: Transform.scale(
                scale: lift,
                alignment: out ? Alignment.centerRight : Alignment.centerLeft,
                child: ClipRect(
                  child: ShaderMask(
                    // Обрезанный пузырь растворяется снизу, а не обрывается.
                    shaderCallback: (r) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, Colors.white, Colors.white.withValues(alpha: clipped ? 0 : 1)],
                      stops: const [0, .82, 1],
                    ).createShader(r),
                    blendMode: BlendMode.dstIn,
                    child: OverflowBox(alignment: Alignment.topCenter, minHeight: rect.height, maxHeight: rect.height, child: bubble),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: y - _gap - _barH,
            left: left,
            right: right,
            child: grow(
              out ? Alignment.bottomRight : Alignment.bottomLeft,
              _panel(
                p,
                radius: _barH / 2,
                child: SizedBox(
                  height: _barH,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(width: 6),
                    for (var i = 0; i < reactions.length; i++)
                      Transform.scale(
                        scale: popAt(i),
                        child: Semantics(
                          label: 'Реакция ${reactions[i]}',
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => pop(reactions[i]),
                            child: Container(
                              width: 42,
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: reactions[i] == reaction ? p.line : null),
                              child: Text(reactions[i], style: const TextStyle(fontSize: 24)),
                            ),
                          ),
                        ),
                      ),
                    Transform.scale(
                      scale: popAt(reactions.length),
                      child: TapIcon(
                        tooltip: 'Другие реакции',
                        onPressed: () => pop('more'),
                        icon: Icon24(Ic.plus, size: 22, color: p.text2),
                      ),
                    ),
                    const SizedBox(width: 2),
                  ]),
                ),
              ),
            ),
          ),
          Positioned(
            top: y + bh + _gap,
            left: left,
            right: right,
            child: grow(
              out ? Alignment.topRight : Alignment.topLeft,
              _panel(
                p,
                radius: 16,
                child: SizedBox(
                  width: 220,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final (gi, g) in groups.indexed) ...[
                      // Между группами — широкая полоса, внутри группы — тонкая линия.
                      if (gi > 0) Container(height: _groupGap, color: p.line.withValues(alpha: .6)),
                      for (final (j, (id, icon, label)) in g.indexed)
                        Builder(builder: (_) {
                          final i = groups.take(gi).fold(0, (n, g) => n + g.length) + j, v = stagger(i);
                          final color = id == 'delete' ? danger : p.text;
                          return Opacity(
                            opacity: v,
                            child: Transform.translate(
                              offset: Offset(0, -6 * (1 - v)),
                              child: InkWell(
                                onTap: () => pop(id),
                                // Пункт темнеет под пальцем: видно, что именно нажмётся.
                                highlightColor: p.text.withValues(alpha: .08),
                                child: Container(
                                  height: _itemH,
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  decoration: BoxDecoration(border: j == 0 ? null : Border(top: BorderSide(color: p.line, width: .5))),
                                  child: Row(children: [
                                    Expanded(child: Text(label, style: TextStyle(fontSize: 15, color: color))),
                                    Icon24(icon, size: 20, color: color),
                                  ]),
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                    InkWell(
                      onTap: details ? () => pop('details') : null,
                      child: Container(
                        height: details ? _itemH : _infoH,
                        width: double.infinity,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        color: p.line.withValues(alpha: .35),
                        child: Opacity(
                          opacity: stagger(count),
                          child: Row(children: [
                            Expanded(child: Text(info, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.text2))),
                            if (details) Icon24(Ic.next, size: 16, color: p.text2),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      },
    );
  }

  static Widget _panel(Palette p, {required double radius, required Widget child}) => Material(
        color: p.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: BorderSide(color: p.line)),
        elevation: 0,
        child: child,
      );
}
