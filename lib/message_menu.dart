import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'theme.dart';

const reactions = ['❤️', '👍', '😂', '😮', '😢', '🔥'];

/// Меню сообщения: фон размывается, копия пузыря отъезжает так, чтобы сверху встали реакции, снизу — действия.
/// Возвращает эмодзи реакции или одно из действий: reply, copy, pin, delete.
Route<String> messageMenuRoute({
  required Rect rect,
  required Widget bubble,
  required bool out,
  required double inset,
  required bool pinned,
  bool copy = true,
  String? reaction,
}) =>
    _MenuRoute(
      (animation) => _Menu(animation: animation, rect: rect, bubble: bubble, out: out, inset: inset, pinned: pinned, copy: copy, reaction: reaction),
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
  Duration get transitionDuration => const Duration(milliseconds: 380);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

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
    required this.copy,
    this.reaction,
  });

  final Animation<double> animation;
  final Rect rect;
  final Widget bubble;
  final bool out, pinned, copy;
  final double inset;
  final String? reaction;

  static const _barH = 52.0, _gap = 8.0, _itemH = 46.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, mq = MediaQuery.of(context), size = mq.size;
    final items = [
      ('reply', Ic.reply, 'Ответить'),
      if (copy) ('copy', Ic.copy, 'Копировать'),
      ('pin', Ic.pin, pinned ? 'Открепить' : 'Закрепить'),
      ('delete', Ic.trash, 'Удалить'),
    ];
    final menuH = items.length * _itemH;
    // Пузырь сдвигается ровно настолько, чтобы реакции и меню влезли в экран.
    // ponytail: пузырь выше свободного места не прокручивается — меню уйдёт за низ; добавить прокрутку, если появятся длинные сообщения.
    final minTop = mq.padding.top + 12 + _barH + _gap;
    final maxTop = size.height - mq.padding.bottom - 12 - menuH - _gap - rect.height;
    final top = maxTop < minTop ? minTop : rect.top.clamp(minTop, maxTop);
    final curved = CurvedAnimation(parent: animation, curve: Motion.screen, reverseCurve: Curves.easeIn);
    final left = out ? null : rect.left + inset, right = out ? size.width - rect.right : null;
    final pop = Navigator.of(context).pop<String>;

    return AnimatedBuilder(
      animation: curved,
      builder: (context, _) {
        final t = curved.value, y = ui.lerpDouble(rect.top, top, t)!;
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
          Positioned(left: rect.left, width: rect.width, top: y, child: IgnorePointer(child: bubble)),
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
                    const SizedBox(width: 6),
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
                      InkWell(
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
