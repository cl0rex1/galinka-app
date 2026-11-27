import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'contacts.dart';
import 'conversation.dart';
import 'icons.dart';
import 'search.dart';
import 'settings.dart';
import 'theme.dart';
import 'widgets.dart';

/// Строка списка чатов. ponytail: демонстрационные данные, пока клиент не подключён к серверу.
class ChatPreview {
  const ChatPreview(
    this.name,
    this.initials,
    this.last,
    this.time, {
    this.unread = 0,
    this.mention = false,
    this.pinned = false,
    this.muted = false,
    this.online = false,
    this.plus = false,
    this.status,
    this.read = false,
    this.saved = false,
    this.group = false,
    this.fresh = false,
    this.members = 14,
  });

  final String name, initials, last, time;
  final int unread;
  final bool mention, pinned, muted, online, plus, read, saved, group;

  /// Только что созданный чат — без демо-переписки.
  final bool fresh;
  final int members;

  /// «печатает…» или «Черновик:» — серым курсивом вместо последнего сообщения.
  final String? status;

  ChatPreview copyWith({int? unread, bool? mention, bool? pinned, bool? muted}) => ChatPreview(
    name,
    initials,
    last,
    time,
    unread: unread ?? this.unread,
    mention: mention ?? this.mention,
    pinned: pinned ?? this.pinned,
    muted: muted ?? this.muted,
    online: online,
    plus: plus,
    status: status,
    read: read,
    saved: saved,
    group: group,
    fresh: fresh,
    members: members,
  );
}

const demoChats = [
  ChatPreview('Избранное', '', 'Купить зерновой кофе', '19:10', pinned: true, saved: true),
  ChatPreview('Пятница у Дениса', 'ПД', '', '20:41', unread: 3, mention: true, pinned: true, status: 'Денис печатает…', group: true),
  ChatPreview('Маша Соколова', 'МС', 'Фото', '20:36', unread: 1, online: true, plus: true),
  ChatPreview('Семья и дача', 'СД', 'Вы: пирог будет к семи', '18:04', read: true, online: true, group: true),
  ChatPreview('Дизайн-кружок', 'ДК', 'Илья: Голосовое, 0:42', '16:22', unread: 12, muted: true, group: true),
  ChatPreview('Антон Ким', 'АК', 'скину исходники после обеда', 'Вчера', status: 'Черновик:'),
  ChatPreview('Неля', 'НЕ', 'Монетка: орёл', 'Пн'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _filter = 0, _tab = 0;
  final _chats = [...demoChats];

  /// Закреплённые сверху, остальные в прежнем порядке.
  List<ChatPreview> get _shown => [
    for (final pinned in [true, false])
      for (final c in _chats)
        if (c.pinned == pinned && (_filter != 1 || c.unread > 0) && (_filter != 2 || c.group)) c,
  ];

  /// Открыть чат; новый (из контактов или созданная группа) встаёт в список.
  void _open(ChatPreview c) {
    final known = _chats.where((x) => x.name == c.name).firstOrNull;
    if (known == null) setState(() => _chats.insert(0, c));
    Navigator.of(context).push(slideRoute(ConversationScreen(chat: known ?? c)));
  }

  void _put(ChatPreview old, ChatPreview neu) => setState(() => _chats[_chats.indexOf(old)] = neu);

  void _remove(ChatPreview c) {
    final i = _chats.indexOf(c), p = context.pal;
    setState(() => _chats.removeAt(i));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Чат «${c.name}» удалён', style: TextStyle(color: p.bg)),
        backgroundColor: p.text,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        action: SnackBarAction(label: 'Вернуть', textColor: p.bg, onPressed: () => setState(() => _chats.insert(i, c))),
      ));
  }

  /// Вправо — прочитать и закрепить, влево — звук и удаление.
  Widget _row(ChatPreview c, bool last) {
    final p = context.pal;
    return _SwipeRow(
      key: ValueKey(c.name),
      start: [
        (
          icon: Ic.read,
          label: c.unread > 0 ? 'Прочитать' : 'Не прочитано',
          bg: p.acc,
          fg: p.onAcc,
          onTap: () => _put(c, c.copyWith(unread: c.unread > 0 ? 0 : 1, mention: false)),
        ),
        (icon: Ic.pin, label: c.pinned ? 'Открепить' : 'Закрепить', bg: p.line2, fg: p.text, onTap: () => _put(c, c.copyWith(pinned: !c.pinned))),
      ],
      end: [
        (icon: Ic.mute, label: c.muted ? 'Со звуком' : 'Без звука', bg: p.line2, fg: p.text, onTap: () => _put(c, c.copyWith(muted: !c.muted))),
        (icon: Ic.trash, label: 'Удалить', bg: p.text, fg: p.bg, onTap: () => _remove(c)),
      ],
      child: _ChatRow(c, last: last),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, unread = _chats.where((c) => c.unread > 0).length, shown = _shown;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _tab == 1
                  ? ContactsView(onOpen: _open, onNewGroup: () => showNewChat(context, onOpen: _open, group: true))
                  : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Чаты',
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.6, color: p.text),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Новый чат',
                        onPressed: () => showNewChat(context, onOpen: _open),
                        icon: Icon24(Ic.pen, color: p.acc),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: SearchField(onTap: () => Navigator.of(context).push(riseRoute(SearchScreen(chats: _shown)))),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Row(
                    children: [
                      _Chip('Все', selected: _filter == 0, onTap: () => setState(() => _filter = 0)),
                      _Chip('Непрочитанные', count: unread, selected: _filter == 1, onTap: () => setState(() => _filter = 1)),
                      _Chip('Группы', selected: _filter == 2, onTap: () => setState(() => _filter = 2)),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: ListView.builder(
                      key: ValueKey(_filter),
                      padding: const EdgeInsets.only(bottom: 110),
                      itemCount: shown.length,
                      itemBuilder: (_, i) => _row(shown[i], i == shown.length - 1),
                    ),
                  ),
                ),
              ],
            ),
            ),
            Positioned(left: 16, right: 16, bottom: 24, child: _TabBar(index: _tab, onTab: (i) => setState(() => _tab = i))),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, {required this.selected, required this.onTap, this.count});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 32,
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? p.text : Colors.transparent, borderRadius: BorderRadius.circular(16)),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: label),
                if (count != null)
                  TextSpan(
                    text: '  $count',
                    style: TextStyle(fontSize: 12, color: selected ? p.bg : p.text2),
                  ),
              ],
            ),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: selected ? p.bg : p.text2),
          ),
        ),
      ),
    );
  }
}

/// Аватарка без фото: одна нейтральная подложка для всех. Подписка — тонкое кольцо цвета акцента.
class Avatar extends StatelessWidget {
  const Avatar(this.initials, {super.key, this.size = 52, this.online = false, this.plus = false, this.icon});

  final String initials;
  final double size;
  final bool online, plus;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: icon != null ? p.acc.withValues(alpha: .14) : p.bubbleIn,
              shape: BoxShape.circle,
              boxShadow: plus ? [BoxShadow(color: p.bg, spreadRadius: 2), BoxShadow(color: p.acc, spreadRadius: 3.5)] : null,
            ),
            child: icon != null
                ? Icon24(icon!, color: p.acc)
                : Text(
                    initials,
                    style: TextStyle(fontSize: size * .32, fontWeight: FontWeight.w600, color: p.text),
                  ),
          ),
          if (online)
            Positioned(
              right: 1,
              bottom: 1,
              child: Container(
                width: size * .25,
                height: size * .25,
                decoration: BoxDecoration(
                  color: p.acc,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.bg, width: 2.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow(this.c, {required this.last});

  final ChatPreview c;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget badge(Widget child, {bool muted = false}) => Container(
      constraints: const BoxConstraints(minWidth: 22),
      height: 22,
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: muted ? p.line : p.acc, borderRadius: BorderRadius.circular(11)),
      child: DefaultTextStyle(
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: muted ? p.text2 : p.onAcc),
        child: child,
      ),
    );
    return InkWell(
      onTap: () => Navigator.of(context).push(slideRoute(ConversationScreen(chat: c))),
      child: SizedBox(
        height: 72,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Avatar(c.initials, online: c.online, plus: c.plus, icon: c.saved ? Ic.bookmark : null),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    border: last ? null : Border(bottom: BorderSide(color: p.line, width: .5)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text),
                            ),
                          ),
                          if (c.pinned) Icon24(Ic.pin, size: 16, color: p.text2),
                          if (c.muted) Icon24(Ic.mute, size: 16, color: p.text2),
                          if (c.read) Icon24(Ic.read, size: 18, color: p.text2),
                          const SizedBox(width: 4),
                          Text(c.time, style: TextStyle(fontSize: 13, color: p.text2)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  if (c.status != null)
                                    TextSpan(
                                      text: c.status,
                                      style: const TextStyle(fontStyle: FontStyle.italic),
                                    ),
                                  if (c.status != null && c.last.isNotEmpty) const TextSpan(text: ' '),
                                  TextSpan(text: c.last),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: p.text2),
                            ),
                          ),
                          if (c.mention) badge(Icon24(Ic.at, size: 14, color: p.onAcc, stroke: 2.2)),
                          if (c.unread > 0) badge(Text('${c.unread}'), muted: c.muted),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _Act = ({String icon, String label, Color bg, Color fg, VoidCallback onTap});

/// Строка, которая сдвигается и открывает кнопки по краям. Отпущенная — встаёт открытой или закрытой.
class _SwipeRow extends StatefulWidget {
  const _SwipeRow({super.key, required this.start, required this.end, required this.child});

  final List<_Act> start, end;
  final Widget child;

  @override
  State<_SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<_SwipeRow> with SingleTickerProviderStateMixin {
  static const _w = 78.0;
  double _dx = 0, _from = 0, _to = 0;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300))
    ..addListener(() => setState(() => _dx = _from + (_to - _from) * Motion.screen.transform(_c.value)));

  void _settle(double to) {
    _from = _dx;
    _to = to;
    _c.forward(from: 0);
  }

  void _release(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0, open = (_dx > 0 ? widget.start : widget.end).length * _w * _dx.sign;
    final keep = _dx.sign * v > 300 || (_dx.sign * v > -300 && _dx.abs() > open.abs() / 2);
    _settle(keep ? open : 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _button(_Act a) => SizedBox(
    width: _w,
    child: Material(
      color: a.bg,
      child: InkWell(
        onTap: () {
          _settle(0);
          a.onTap();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon24(a.icon, size: 22, color: a.fg),
            const SizedBox(height: 4),
            Text(a.label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: a.fg)),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GestureDetector(
      onHorizontalDragStart: (_) => _c.stop(),
      onHorizontalDragUpdate: (d) => setState(() => _dx = (_dx + d.primaryDelta!).clamp(-widget.end.length * _w, widget.start.length * _w)),
      onHorizontalDragEnd: _release,
      child: ClipRect(
        child: Stack(
          children: [
            // Кнопки видны только с той стороны, куда сдвинута строка.
            if (_dx != 0)
              Positioned.fill(
                child: Row(
                  mainAxisAlignment: _dx > 0 ? MainAxisAlignment.start : MainAxisAlignment.end,
                  children: [for (final a in _dx > 0 ? widget.start : widget.end) _button(a)],
                ),
              ),
            Transform.translate(
              offset: Offset(_dx, 0),
              child: ColoredBox(
                color: p.bg,
                // Открытая строка по нажатию закрывается, а не открывает чат.
                child: _dx == 0
                    ? widget.child
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _settle(0),
                        child: AbsorbPointer(child: widget.child),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Нижняя капсула разделов.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onTab});

  final int index;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget tab(String icon, String label, {bool on = false, VoidCallback? onTap}) => Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon24(icon, color: on ? p.text : p.text2, stroke: on ? 2.2 : 1.8),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: on ? p.text : p.text2),
              ),
            ],
          ),
        ),
      ),
    );
    // Стекло: список виден сквозь панель размытым.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .22), blurRadius: 28, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: p.surface.withValues(alpha: .62),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: p.text.withValues(alpha: .08)),
            ),
            child: Stack(
              children: [
                // Подложка выбранного раздела переезжает под нужную вкладку.
                AnimatedAlign(
                  alignment: Alignment(-1 + index * 2 / 2, 0),
                  duration: const Duration(milliseconds: 420),
                  curve: Motion.screen,
                  child: FractionallySizedBox(
                    widthFactor: 1 / 3,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: p.text.withValues(alpha: .09), borderRadius: BorderRadius.circular(27)),
                    ),
                  ),
                ),
                Row(
                  children: [
                    tab(Ic.chats, 'Чаты', on: index == 0, onTap: () => onTab(0)),
                    tab(Ic.user, 'Контакты', on: index == 1, onTap: () => onTab(1)),
                    tab(Ic.gear, 'Настройки', onTap: () => Navigator.of(context).push(slideRoute(const SettingsScreen()))),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Route<T> slideRoute<T>(Widget page) => SlideRoute<T>(page);

/// Экран въезжает справа, предыдущий отступает на четверть. Назад — свайпом от левого края.
class SlideRoute<T> extends PageRoute<T> {
  SlideRoute(this.page);

  final Widget page;

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => page;

  /// Пока палец ведёт экран, движение линейное: экран идёт ровно за пальцем.
  static Animation<Offset> _slide(BuildContext context, Animation<double> a, Offset from, Offset to) =>
      Tween(begin: from, end: to).animate(Navigator.of(context).userGestureInProgress ? a : CurvedAnimation(parent: a, curve: Motion.screen));

  /// Отступ нижнего экрана. Отдаётся и ему самому, какой бы переход у него ни был.
  static Widget _under(BuildContext context, Animation<double> _, Animation<double> secondary, bool _, Widget? child) =>
      SlideTransition(position: _slide(context, secondary, Offset.zero, const Offset(-.24, 0)), child: child);

  @override
  DelegatedTransitionBuilder get delegatedTransition => _under;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final width = MediaQuery.sizeOf(context).width;
    // Пока палец на экране, анимация не завершена — жест нельзя снимать посреди движения.
    final canSwipe = isCurrent && !isFirst && (animation.isCompleted || navigator!.userGestureInProgress);
    return _under(
      context,
      animation,
      secondaryAnimation,
      false,
      SlideTransition(
        position: _slide(context, animation, const Offset(1, 0), Offset.zero),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 24,
              child: canSwipe
                  ? GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: (_) => navigator!.didStartUserGesture(),
                      onHorizontalDragUpdate: (d) => controller!.value -= d.primaryDelta! / width,
                      onHorizontalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
                      onHorizontalDragCancel: () => _release(0),
                    )
                  : const SizedBox(),
            ),
          ],
        ),
      ),
    );
  }

  void _release(double velocity) {
    final c = controller!, nav = navigator!;
    if (!nav.userGestureInProgress) return;
    if (velocity > 700 || (velocity > -700 && c.value < .6)) {
      nav.pop();
      if (c.isAnimating) {
        c.animateBack(0, duration: Duration(milliseconds: (300 * c.value).round()), curve: Curves.easeOut);
      }
    } else {
      c.animateTo(
        1,
        duration: Duration(milliseconds: (300 * (1 - c.value)).round()),
        curve: Curves.easeOut,
      );
    }
    if (!c.isAnimating) return nav.didStopUserGesture();
    late final AnimationStatusListener done;
    done = (_) {
      c.removeStatusListener(done);
      nav.didStopUserGesture();
    };
    c.addStatusListener(done);
  }
}
