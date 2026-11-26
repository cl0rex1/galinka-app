import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'conversation.dart';
import 'icons.dart';
import 'settings.dart';
import 'theme.dart';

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
  });

  final String name, initials, last, time;
  final int unread;
  final bool mention, pinned, muted, online, plus, read, saved, group;

  /// «печатает…» или «Черновик:» — серым курсивом вместо последнего сообщения.
  final String? status;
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
  int _filter = 0;

  List<ChatPreview> get _shown => switch (_filter) {
    1 => [
      for (final c in demoChats)
        if (c.unread > 0) c,
    ],
    2 => [
      for (final c in demoChats)
        if (c.group) c,
    ],
    _ => demoChats,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal, unread = demoChats.where((c) => c.unread > 0).length;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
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
                        onPressed: () {},
                        icon: Icon24(Ic.pen, color: p.acc),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 40,
                  margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    children: [
                      Icon24(Ic.search, size: 20, color: p.text2),
                      const SizedBox(width: 8),
                      Text('Поиск', style: TextStyle(fontSize: 15, color: p.text2)),
                    ],
                  ),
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
                      itemCount: _shown.length,
                      itemBuilder: (_, i) => _ChatRow(_shown[i], last: i == _shown.length - 1),
                    ),
                  ),
                ),
              ],
            ),
            const Positioned(left: 16, right: 16, bottom: 24, child: _TabBar()),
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

/// Нижняя капсула разделов.
class _TabBar extends StatelessWidget {
  const _TabBar();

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
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: p.line),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Row(
        children: [
          tab(Ic.chats, 'Чаты', on: true),
          tab(Ic.user, 'Контакты'),
          tab(Ic.gear, 'Настройки', onTap: () => Navigator.of(context).push(slideRoute(const SettingsScreen()))),
        ],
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
