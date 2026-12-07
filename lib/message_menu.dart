import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'theme.dart';
import 'widgets.dart';

const reactions = ['❤️', '👍', '😂', '😮', '😢', '🔥'];

/// Меню сообщения: фон размывается, копия пузыря отъезжает так, чтобы сверху встали реакции, снизу — действия.
/// Возвращает эмодзи реакции или одно из действий: reply, copy, edit, pin, delete, more (весь выбор реакций).
PopupRoute<String> messageMenuRoute({
  required Rect rect,
  required Widget bubble,
  required bool out,
  required double inset,
  required bool pinned,
  required String info,
  bool copy = true,
  bool edit = false,
  String? reaction,
}) =>
    _MenuRoute(
      (animation) => _Menu(
          animation: animation, rect: rect, bubble: bubble, out: out, inset: inset, pinned: pinned, info: info, copy: copy, edit: edit, reaction: reaction),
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
  Duration get transitionDuration => const Duration(milliseconds: 420);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);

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
    required this.copy,
    required this.edit,
    this.reaction,
  });

  final Animation<double> animation;
  final Rect rect;
  final Widget bubble;
  final bool out, pinned, copy, edit;
  final double inset;
  final String info;
  final String? reaction;

  static const _barH = 52.0, _gap = 8.0, _itemH = 46.0, _infoH = 34.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, mq = MediaQuery.of(context), size = mq.size;
    final items = [
      ('reply', Ic.reply, 'Ответить'),
      if (copy) ('copy', Ic.copy, 'Копировать'),
      if (edit) ('edit', Ic.pen, 'Изменить'),
      ('forward', Ic.forward, 'Переслать'),
      ('pin', Ic.pin, pinned ? 'Открепить' : 'Закрепить'),
      ('select', Ic.select, 'Выбрать'),
      ('delete', Ic.trash, 'Удалить'),
    ];
    final menuH = items.length * _itemH + _infoH;
    // Пузырь сдвигается ровно настолько, чтобы реакции и меню влезли в экран.
    // ponytail: пузырь выше свободного места не прокручивается — меню уйдёт за низ; добавить прокрутку, если появятся длинные сообщения.
    final minTop = mq.padding.top + 12 + _barH + _gap;
    final maxTop = size.height - mq.padding.bottom - 12 - menuH - _gap - rect.height;
    final top = maxTop < minTop ? minTop : rect.top.clamp(minTop, maxTop);
    final curved = CurvedAnimation(parent: animation, curve: Motion.screen, reverseCurve: Curves.easeIn);
    final left = out ? null : rect.left + inset, right = out ? size.width - rect.right : null;
    final nav = Navigator.of(context);
    void pop([String? pick]) {
      if (pick != null) HapticFeedback.selectionClick();
      nav.pop(pick);
    }

    // Пункты появляются по очереди сверху вниз, уходят все разом.
    double stagger(int i) => animation.status == AnimationStatus.reverse
        ? curved.value
        : Motion.screen.transform(((animation.value - .12 - i * .06) / .55).clamp(0.0, 1.0));

    return AnimatedBuilder(
      animation: curved,
      builder: (context, _) {
        final t = curved.value, y = ui.lerpDouble(rect.top, top, t)!;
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
            child: IgnorePointer(child: Transform.scale(scale: lift, alignment: out ? Alignment.centerRight : Alignment.centerLeft, child: bubble)),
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
            top: y + rect.height + _gap,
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
                    for (final (i, (id, icon, label)) in items.indexed)
                      Builder(builder: (_) {
                        final v = stagger(i);
                        return Opacity(
                          opacity: v,
                          child: Transform.translate(
                            offset: Offset(0, -6 * (1 - v)),
                            child: InkWell(
                              onTap: () => pop(id),
                              child: Container(
                                height: _itemH,
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.line, width: .5))),
                                child: Row(children: [
                                  Expanded(child: Text(label, style: TextStyle(fontSize: 15, color: p.text))),
                                  Icon24(icon, size: 20, color: p.text),
                                ]),
                              ),
                            ),
                          ),
                        );
                      }),
                    Container(
                      height: _infoH,
                      width: double.infinity,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      color: p.line.withValues(alpha: .35),
                      child: Opacity(opacity: stagger(items.length), child: Text(info, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.text2))),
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
