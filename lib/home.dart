import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'appearance.dart';
import 'contacts.dart';
import 'hotbar.dart';
import 'conversation.dart';
import 'empty.dart';
import 'icons.dart';
import 'keys.dart';
import 'live.dart';
import 'media.dart';
import 'prefs.dart';
import 'search.dart';
import 'settings.dart';
import 'theme.dart';
import 'widgets.dart';

/// Строка списка чатов. ponytail: демонстрационные данные, пока клиент не подключён к серверу.
/// Число со словом в нужной форме: plural(3, 'контакт', 'контакта', 'контактов') — «3 контакта».
String plural(int n, String one, String few, String many) =>
    '$n ${n % 10 == 1 && n % 100 != 11 ? one : n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14) ? few : many}';

/// «1 участник», «3 участника», «14 участников».
String participants(int n) => plural(n, 'участник', 'участника', 'участников');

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
    this.id,
    this.archived = false,
    this.person,
    this.lastId,
    this.owner = true,
    this.pin,
    this.avatar,
    this.ownerId,
    this.readAt,
    this.draft = '',
  });

  /// Номер фото на сервере.
  final String? avatar;

  /// Владелец группы; по нему он подписан среди участников.
  final String? ownerId;

  /// До какого времени чат прочитан: дальше — «Новые сообщения».
  final DateTime? readAt;

  /// Недописанное сообщение: своё с этого или другого устройства.
  final String draft;

  /// Номер чата на сервере; null — демо-чат.
  final String? id, lastId;
  final bool archived;

  /// Собеседник личного чата.
  final Contact? person;

  /// Может закреплять сообщения и удалять чужие: владелец группы или личный чат.
  final bool owner;
  final ({String id, String text})? pin;

  /// По чему чат узнают в списках: номер, а у демо — имя.
  String get key => id ?? name;

  final String name, initials, last, time;
  final int unread;
  final bool mention, pinned, muted, online, plus, read, saved, group;

  /// Только что созданный чат — без демо-переписки.
  final bool fresh;
  final int members;

  /// «печатает…» или «Черновик:» — серым курсивом вместо последнего сообщения.
  final String? status;

  ChatPreview copyWith({int? unread, bool? mention, bool? pinned, bool? muted}) => _with(status, unread: unread, mention: mention, pinned: pinned, muted: muted);

  /// Тот же чат с «печатает…» или без него.
  ChatPreview withStatus(String? status) => _with(status);

  ChatPreview withDraft(String draft) => _with(status, draft: draft);

  ChatPreview _with(String? status, {int? unread, bool? mention, bool? pinned, bool? muted, String? draft}) => ChatPreview(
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
    id: id,
    archived: archived,
    person: person,
    lastId: lastId,
    owner: owner,
    pin: pin,
    avatar: avatar,
    ownerId: ownerId,
    readAt: readAt,
    draft: draft ?? this.draft,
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

/// Круглое фото поверх букв: проявляется, когда загрузилось.
class AvatarPhoto extends StatelessWidget {
  const AvatarPhoto(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) => ClipOval(
        child: Image(
          image: RemoteImage('/avatars/$id'),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const SizedBox(),
          frameBuilder: (_, child, frame, now) => now ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Motion.short, child: child),
        ),
      );
}

/// Открыть чат на сервере. У человека из поиска чата ещё может не быть — тогда он создаётся.
Future<void> openChat(BuildContext context, ChatPreview c, {Msg? focus}) async {
  final nav = Navigator.of(context);
  try {
    final chat = Live.i == null || c.id != null ? c : await Live.i!.direct(c.person!);
    if (nav.mounted) nav.push(slideRoute(ConversationScreen(chat: chat, focus: focus)));
  } on ApiError catch (e) {
    if (context.mounted) showToast(context, e.message, icon: Ic.info);
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _filter = 0, _tab = 0;
  late final _chats = [if (_live == null) ...demoChats];
  final _archived = <ChatPreview>[];

  /// Настоящий вход; null — «Без входа», с демо-чатами.
  final _live = Live.i;

  @override
  void initState() {
    super.initState();
    _live?.addListener(_sync);
    if (_live != null) _take(_live.chats);
    // Веб открыли по ссылке-приглашению.
    if (inviteToken('${Uri.base}') case final token? when kIsWeb && _live != null && !_invited) {
      _invited = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? joinGroup(context, token) : null);
    }
  }

  static bool _invited = false;

  @override
  void dispose() {
    _live?.removeListener(_sync);
    super.dispose();
  }

  void _sync() => setState(() => _take(_live!.chats));

  void _take(List<ChatPreview> all) {
    _chats
      ..clear()
      ..addAll(all.where((c) => !c.archived));
    _archived
      ..clear()
      ..addAll(all.where((c) => c.archived));
  }

  /// Настройка чата на сервере. Строка уже изменилась на экране; отказ возвращает её и говорит почему.
  Future<void> _tell(Future<void> Function(Live) ask) async {
    final live = _live;
    if (live == null) return;
    try {
      await ask(live);
    } on ApiError catch (e) {
      if (!mounted) return;
      _sync();
      showToast(context, e.message, icon: Ic.info, bottom: 96);
    }
  }

  /// Закреплённые сверху, остальные в прежнем порядке.
  List<ChatPreview> get _shown => [
    for (final pinned in [true, false])
      for (final c in _chats)
        if (c.pinned == pinned && (_filter != 1 || c.unread > 0) && (_filter != 2 || c.group)) c,
  ];

  /// Открыть чат; новый (из контактов или созданная группа) встаёт в список.
  Future<void> _open(ChatPreview c, {Msg? focus}) async {
    if (_live != null) return openChat(context, c, focus: focus);
    final known = _chats.where((x) => x.name == c.name).firstOrNull;
    if (known == null) setState(() => _chats.insert(0, c));
    Navigator.of(context).push(slideRoute(ConversationScreen(chat: known ?? c, focus: focus)));
  }

  void _put(ChatPreview old, ChatPreview neu) {
    final i = _chats.indexWhere((c) => c.key == old.key); // список мог обновиться с сервера
    if (i >= 0) setState(() => _chats[i] = neu);
  }

  /// Плашка внизу с «Вернуть»: удаление и архив отменяются одним нажатием.
  void _undo(String text, String icon, VoidCallback back) =>
      showToast(context, text, icon: icon, action: 'Вернуть', onAction: () => setState(back), bottom: 96);

  void _remove(ChatPreview c) {
    final i = _chats.indexOf(c);
    setState(() => _chats.removeAt(i));
    _undo('Чат «${c.name}» удалён', Ic.trash, () => _chats.contains(c) ? null : _chats.insert(math.min(i, _chats.length), c));
  }

  void _archive(ChatPreview c) {
    final i = _chats.indexOf(c);
    setState(() {
      _chats.removeAt(i);
      _archived.insert(0, c);
    });
    _tell((l) => l.prefs(c, archived: true));
    // Чат могли уже вернуть из архива — тогда «Вернуть» ничего не делает. Список мог обновиться: ищем по ключу.
    _undo('Чат «${c.name}» в архиве', Ic.archive, () {
      final j = _archived.indexWhere((x) => x.key == c.key);
      if (j < 0) return;
      _chats.insert(math.min(i, _chats.length), _archived.removeAt(j));
      _tell((l) => l.prefs(c, archived: false));
    });
  }

  void _unarchive(ChatPreview c) {
    hideToast();
    setState(() {
      _archived.removeWhere((x) => x.key == c.key);
      _chats.insert(0, c);
    });
    _tell((l) => l.prefs(c, archived: false));
  }

  /// Вправо — «Закрепить», дотянуть — прочитать. Влево — звук и удаление, дотянуть — в архив.
  Widget _row(ChatPreview c, bool last) {
    final p = context.pal;
    final del = (icon: Ic.trash, label: 'Удалить', bg: p.text, fg: p.bg, onTap: () => _remove(c));
    final arch = (icon: Ic.archive, label: 'В архив', bg: p.acc, fg: p.onAcc, onTap: () => _archive(c));
    return _SwipeRow(
      key: ValueKey(c.key),
      start: [
        (icon: Ic.pin, label: c.pinned ? 'Открепить' : 'Закрепить', bg: p.bubbleIn, fg: p.text, onTap: () {
          _put(c, c.copyWith(pinned: !c.pinned));
          _tell((l) => l.prefs(c, pinned: !c.pinned));
        }),
        // Пометить непрочитанным сервер не умеет: остаётся только «Прочитать».
        if (_live == null || c.unread > 0) (
          icon: Ic.read,
          label: c.unread > 0 ? 'Прочитать' : 'Пометить',
          bg: p.acc,
          fg: p.onAcc,
          onTap: () {
            _put(c, c.copyWith(unread: c.unread > 0 ? 0 : 1, mention: false));
            if (c.lastId case final last?) _tell((l) => l.read(c.id!, last));
          },
        ),
      ],
      end: [
        (icon: c.muted ? Ic.sound : Ic.mute, label: c.muted ? 'Со звуком' : 'Без звука', bg: p.bubbleIn, fg: p.text, onTap: () {
          _put(c, c.copyWith(muted: !c.muted));
          _tell((l) => l.prefs(c, muted: !c.muted));
        }),
        // Крайняя кнопка срабатывает полным свайпом: какая — выбирается в настройках «Чатов».
        // Удалить чат целиком сервер пока не умеет — только убрать в архив.
        ..._live != null ? [arch] : Prefs.i.fullSwipeDeletes ? [arch, del] : [del, arch],
      ],
      child: _ChatRow(c, last: last),
    );
  }

  /// Строка «Архив» над чатами: кто там лежит, по нажатию — сам архив.
  Widget _archiveRow() => _ChatRow(
        ChatPreview('Архив', '', _archived.map((c) => c.name).join(', '), '', unread: _archived.fold(0, (n, c) => n + c.unread)),
        last: false,
        icon: Ic.archive,
        onTap: () {
          hideToast();
          Navigator.of(context)
            .push(slideRoute(_ArchiveScreen(chats: _archived, onRestore: _unarchive)))
            .then((_) => mounted ? setState(() {}) : null);
        },
      );

  @override
  Widget build(BuildContext context) {
    final p = context.pal, unread = _chats.where((c) => c.unread > 0).length, shown = _shown;
    final arch = _filter == 0 && _archived.isNotEmpty;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // Раздел меняется сразу, как в Telegram и iOS: движется только «таблетка» в меню.
            // Затухание давало то мигание пустым фоном, то наложение двух списков.
            KeyedSubtree(
                key: ValueKey(_tab),
                child: _tab == 2
                  ? const SettingsScreen(tab: true)
                  : _tab == 1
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
                          _live?.offline ?? false ? 'Нет связи…' : 'Чаты',
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -.6, color: p.text),
                        ),
                      ),
                      // Новый чат — в круге у меню; здесь карандаш, только если круг занят другим.
                      ListenableBuilder(
                        listenable: Prefs.i,
                        builder: (context, _) => Prefs.i.barAction == 'new'
                            ? const SizedBox(height: 48)
                            : TapIcon(
                                tooltip: 'Новый чат',
                                onPressed: () => showNewChat(context, onOpen: _open),
                                icon: Icon24(Ic.pen, color: p.acc),
                              ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                  child: SearchField(onTap: (at) => Navigator.of(context).push(foamRoute(SearchScreen(chats: _chats, onOpen: _open), from: at))),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: Row(
                    children: [
                      _Chip('Все', selected: _filter == 0, onTap: () => setState(() => _filter = 0)),
                      _Chip('Непрочитанные', count: unread, selected: _filter == 1, onTap: () => setState(() => _filter = 1)),
                      _Chip('Группы', selected: _filter == 2, onTap: () => setState(() => _filter = 2)),
                    ],
                  ),
                ),
                if (_live case final live? when live.wantsCode) _CodeCard(live.keys),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.short,
                    child: ListView.builder(
                      key: ValueKey(_filter),
                      padding: const EdgeInsets.only(bottom: 110),
                      itemCount: shown.length + (arch ? 1 : 0),
                      itemBuilder: (_, i) => arch && i == 0 ? _SwipeRow(key: const ValueKey('archive'), child: _archiveRow()) : _row(shown[i - (arch ? 1 : 0)], i == shown.length - (arch ? 0 : 1)),
                    ),
                  ),
                ),
              ],
            ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: ListenableBuilder(
                listenable: Prefs.i,
                builder: (context, _) => Hotbar(
                  index: _tab,
                  onTab: (i) => setState(() => _tab = i),
                  action: switch (Prefs.i.barAction) {
                    'new' => (icon: Ic.pen, label: 'Новый чат', onTap: (_) => showNewChat(context, onOpen: _open)),
                    'search' => (
                        icon: Ic.search,
                        label: 'Поиск',
                        onTap: (at) => Navigator.of(context).push(foamRoute(SearchScreen(chats: _chats, onOpen: _open), from: at)),
                      ),
                    _ => null,
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Просьба сохранить или ввести код восстановления: висит над чатами, пока это не сделано.
class _CodeCard extends StatelessWidget {
  const _CodeCard(this.keys);

  final Keys keys;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, enter = keys.state == KeyState.locked;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Material(
        color: p.bubbleIn,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(slideRoute(RecoveryPage(keys))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(enter ? 'Введите код восстановления' : 'Сохраните код восстановления', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                  const SizedBox(height: 2),
                  Text(enter ? 'Без него часть чатов здесь не прочитать' : 'Он вернёт переписку, если потеряете телефон', style: TextStyle(fontSize: 13, height: 1.35, color: p.text2)),
                ]),
              ),
            ]),
          ),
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
      // Капсула 32 в высоту, а палец ловится на 48: поля сверху, снизу и справа тоже нажимаются.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8, right: 6),
          child: AnimatedContainer(
          duration: Motion.short,
          height: 32,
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
      ),
    );
  }
}

/// Аватарка без фото: одна нейтральная подложка для всех. Подписка — тонкое кольцо цвета акцента.
class Avatar extends StatelessWidget {
  const Avatar(this.initials, {super.key, this.photo, this.size = 52, this.online = false, this.plus = false, this.icon, this.onCard = false});

  final String initials;
  final double size;

  /// Номер фото на сервере; без него и пока оно грузится — буквы.
  final String? photo;
  final bool online, plus;

  /// На карточке цвета пузыря: подложка темнее, иначе круг сливается с карточкой.
  final bool onCard;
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
              color: icon != null ? p.acc.withValues(alpha: .14) : onCard ? p.line : p.bubbleIn,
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
          if (photo != null && icon == null) Positioned.fill(child: AvatarPhoto(photo!)),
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
                  border: Border.all(color: onCard ? p.bubbleIn : p.bg, width: 2.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow(this.c, {required this.last, this.icon, this.onTap});

  final ChatPreview c;
  final bool last;

  /// Значок вместо букв на аватаре и своё нажатие — для строки «Архив».
  final String? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, typing = c.status?.contains('печатает') ?? false;
    Widget badge(Widget child, {bool muted = false, Key? key}) => Container(
      key: key,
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
      onTap: onTap ?? () => Navigator.of(context).push(slideRoute(ConversationScreen(chat: c))),
      child: SizedBox(
        height: 72,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Avatar(c.initials, photo: c.avatar, online: c.online, plus: c.plus, icon: icon ?? (c.saved ? Ic.bookmark : null)),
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
                                  if (typing)
                                    TextSpan(text: c.status, style: TextStyle(color: p.acc, fontWeight: FontWeight.w500))
                                  else if (c.draft.isNotEmpty) ...[
                                    TextSpan(text: 'Черновик: ', style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
                                    TextSpan(text: c.draft),
                                  ] else if (c.status != null)
                                    TextSpan(
                                      text: c.status,
                                      // «печатает» — цветом акцента и без прежнего сообщения рядом, «Черновик:» — основным цветом, без курсива.
                                      style: TextStyle(color: p.text, fontWeight: FontWeight.w500),
                                    ),
                                  if (!typing && c.draft.isEmpty) TextSpan(text: c.status == null ? c.last : ' ${c.last}'),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: p.text2),
                            ),
                          ),
                          if (c.mention) badge(Icon24(Ic.at, size: 14, color: p.onAcc, stroke: 2.2)),
                          // Счётчик: новое число выскакивает с пружинкой, прочитанный счётчик сжимается.
                          AnimatedSwitcher(
                            duration: Motion.long,
                            reverseDuration: Motion.fast,
                            switchInCurve: Motion.pop,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                            layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerRight, children: [...previous, ?current]),
                            child: c.unread > 0 ? badge(Text('${c.unread}'), muted: c.muted, key: ValueKey(c.unread)) : const SizedBox.shrink(),
                          ),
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

/// Строку тянут в любую сторону: вправо открываются [start], влево — [end]. Кнопки в списке идут от края экрана
/// к строке: первая проявляется первой, последняя стоит у самой строки. Дотянули строку за половину ширины —
/// последняя кнопка забирает всё место, телефон щёлкает, и отпущенный палец сразу её нажимает.
/// Защита от случайного сдвига: первые 28 пикселей — мёртвая зона, открыта всегда одна строка.
class _SwipeRow extends StatefulWidget {
  const _SwipeRow({super.key, this.start = const [], this.end = const [], required this.child});

  final List<_Act> start, end;
  final Widget child;

  @override
  State<_SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<_SwipeRow> with SingleTickerProviderStateMixin {
  static const _slot = 70.0, _deadZone = 28.0;
  static final _opened = ValueNotifier<_SwipeRowState?>(null);

  double _dx = 0, _from = 0, _to = 0, _base = 0, _pull = 0;
  bool _armed = false;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 340))
    ..addListener(() => setState(() => _dx = _from + (_to - _from) * Motion.screen.transform(_c.value)));

  /// Где строка стоит открытой: влево — минус, вправо — плюс.
  double _openAt(double dx) => dx < 0 ? -widget.end.length * _slot : widget.start.length * _slot;
  double get _width => context.size?.width ?? 400;

  void _settle(double to) {
    if (to != 0 && _opened.value != this) {
      _opened.value?._settle(0);
      _opened.value = this;
    }
    if (to == 0 && _opened.value == this) _opened.value = null;
    _from = _dx;
    _to = to;
    _c.forward(from: 0);
  }

  void _start(DragStartDetails _) {
    _c.stop();
    _base = _dx;
    _pull = 0;
    _armed = false;
  }

  void _update(DragUpdateDetails d) {
    _pull += d.primaryDelta!;
    // Закрытая строка стоит на месте, пока палец не ушёл дальше мёртвой зоны.
    var next = _base != 0 ? _base + _pull : _pull > 0 ? math.max(0.0, _pull - _deadZone) : math.min(0.0, _pull + _deadZone);
    if (next > 0 && widget.start.isEmpty || next < 0 && widget.end.isEmpty) next = 0;
    next = next.clamp(-_width * .9, _width * .9);
    final open = _openAt(next).abs();
    if (next.abs() >= open && _dx.abs() < open) Haptic.selectionClick();
    final armed = next.abs() > _width * .5;
    if (armed != _armed) {
      armed ? Haptic.mediumImpact() : Haptic.selectionClick();
      _armed = armed;
    }
    setState(() => _dx = next);
  }

  void _release(DragEndDetails d) {
    if (_armed) {
      final act = (_dx < 0 ? widget.end : widget.start).last;
      _armed = false;
      _settle(0);
      act.onTap();
      return;
    }
    final v = d.primaryVelocity ?? 0, open = _openAt(_dx);
    final keep = _dx < 0 ? v < -400 || (v < 400 && _dx < open / 2) : _dx > 0 && (v > 400 || (v > -400 && _dx > open / 2));
    _settle(keep ? open : 0);
  }

  @override
  void dispose() {
    // Во время снятия дерева соседей перестраивать нельзя — сообщаем им после кадра.
    WidgetsBinding.instance.addPostFrameCallback((_) => _opened.value == this ? _opened.value = null : null);
    _c.dispose();
    super.dispose();
  }

  Widget _button(_Act a, double reveal, bool big) {
    final p = context.pal;
    return Opacity(
      opacity: reveal,
      child: Transform.scale(
        scale: (.4 + .6 * Curves.easeOutBack.transform(reveal)) * (big ? 1.12 : 1),
        child: Semantics(
          button: true,
          label: a.label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _settle(0);
              a.onTap();
            },
            child: SizedBox(
              width: _slot,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: a.bg, shape: BoxShape.circle),
                    child: Icon24(a.icon, size: 20, color: a.fg),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    a.label,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: p.text2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, left = _dx < 0, acts = left ? widget.end : widget.start, n = acts.length, w = _dx.abs();
    // Касание мимо открытой строки закрывает её, и больше ничего: соседние строки его не слышат.
    return ValueListenableBuilder(
      valueListenable: _opened,
      builder: (context, open, _) => TapRegion(
      enabled: open == this,
      onTapOutside: (_) => _settle(0),
      child: GestureDetector(
      onHorizontalDragStart: _start,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _release,
      child: ClipRect(
        child: Stack(
          children: [
            if (_dx != 0 && n > 0)
              Positioned(
                top: 0,
                bottom: 0,
                left: left ? null : 0,
                right: left ? 0 : null,
                width: math.max(w, n * _slot),
                child: Row(
                  mainAxisAlignment: left ? MainAxisAlignment.end : MainAxisAlignment.start,
                  children: [
                    for (var j = 0; j < n; j++)
                      Builder(builder: (context) {
                        // Влево кнопки стоят справа налево от края, вправо — слева направо.
                        final k = left ? n - 1 - j : j, a = acts[k], last = k == n - 1;
                        final reveal = ((w - k * _slot) / _slot).clamp(0.0, 1.0);
                        if (_armed && !last) return const SizedBox.shrink();
                        // Последняя кнопка растягивается на всё, что открылось сверх кнопок, и держится у строки.
                        return SizedBox(
                          width: last ? (_armed ? w : _slot + math.max(0.0, w - n * _slot)) : _slot,
                          child: Align(alignment: left ? Alignment.centerLeft : Alignment.centerRight, child: _button(a, reveal, _armed)),
                        );
                      }),
                  ],
                ),
              ),
            Transform.translate(
              offset: Offset(_dx, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.bg,
                  // Тень со стороны кнопок отделяет от них строку.
                  boxShadow: _dx == 0 ? null : [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 16, offset: Offset(left ? 4 : -4, 0))],
                ),
                // Открытая строка по нажатию закрывается, а не открывает чат.
                child: _dx == 0
                    ? IgnorePointer(ignoring: open != null && open != this, child: widget.child)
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
      ),
      ),
    );
  }
}

/// Архив: чаты, убранные свайпом. Свайп влево или дотянуть — вернуть в список.
class _ArchiveScreen extends StatefulWidget {
  const _ArchiveScreen({required this.chats, required this.onRestore});

  final List<ChatPreview> chats;
  final ValueChanged<ChatPreview> onRestore;

  @override
  State<_ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<_ArchiveScreen> {
  @override
  Widget build(BuildContext context) {
    final p = context.pal, chats = widget.chats;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              TapIcon(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
              Text('Архив', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
            ]),
            Expanded(
              child: chats.isEmpty
                  ? Center(
                      child: EmptyState(
                        Figure.archive,
                        'В архиве пусто',
                        // Полный свайп влево архивирует, только если в настройках не выбрано «Удалить».
                        sub: Prefs.i.fullSwipeDeletes ? 'Смахните чат влево и нажмите «В архив»' : 'Полностью смахните чат влево, и он окажется здесь',
                      ),
                    )
                  : ListView.builder(
                      itemCount: chats.length,
                      itemBuilder: (_, i) => _SwipeRow(
                        key: ValueKey(chats[i].name),
                        end: [
                          (
                            icon: Ic.unarchive,
                            label: 'Вернуть',
                            bg: p.acc,
                            fg: p.onAcc,
                            onTap: () {
                              widget.onRestore(chats[i]);
                              setState(() {});
                            },
                          ),
                        ],
                        child: _ChatRow(chats[i], last: i == chats.length - 1),
                      ),
                    ),
            ),
          ],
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
  Duration get transitionDuration => Duration(milliseconds: Prefs.i.still ? 0 : 320);
  @override
  Duration get reverseTransitionDuration => transitionDuration; // назад тем же ходом, что и вперёд

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => page;

  /// Пока палец ведёт экран, движение линейное: экран идёт ровно за пальцем.
  /// Назад кривая отражена: экран сразу уходит быстро, а не стоит первую треть перехода.
  static Animation<Offset> _slide(BuildContext context, Animation<double> a, Offset from, Offset to) => Tween(begin: from, end: to).animate(
      Navigator.of(context).userGestureInProgress ? a : CurvedAnimation(parent: a, curve: Motion.slide, reverseCurve: Motion.slide.flipped));

  /// Отступ нижнего экрана. Отдаётся и ему самому, какой бы переход у него ни был.
  static Widget _under(BuildContext context, Animation<double> _, Animation<double> secondary, bool _, Widget? child) =>
      SlideTransition(position: _slide(context, secondary, Offset.zero, const Offset(-.24, 0)), child: child);

  @override
  DelegatedTransitionBuilder get delegatedTransition => _under;

  /// Отъезжает только под таким же выезжающим экраном. Под кружками профиля, поиском и
  /// просмотром фото экран стоит на месте, иначе справа открывается пустая полоса.
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => nextRoute is SlideRoute;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final width = MediaQuery.sizeOf(context).width;
    // Пока палец на экране, анимация не завершена — жест нельзя снимать посреди движения.
    final canSwipe = isCurrent && !isFirst && (animation.isCompleted || navigator!.userGestureInProgress);
    return _SystemBackSwipe(route: this, child: _under(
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
    ));
  }

  void _release(double velocity) {
    final c = controller!, nav = navigator!;
    if (!nav.userGestureInProgress) return;
    if (velocity > 700 || (velocity > -700 && c.value < .6)) {
      nav.pop();
      if (c.isAnimating) {
        c.animateBack(0, duration: Duration(milliseconds: (320 * c.value).round()), curve: Motion.slide);
      }
    } else {
      c.animateTo(
        1,
        duration: Duration(milliseconds: (320 * (1 - c.value)).round()),
        curve: Motion.slide,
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

/// Системный жест «Назад» от края на Android 14+ (включён в манифесте ветки `android`):
/// экран едет за пальцем так же, как при своём свайпе, а не закрывается рывком в конце.
/// На других платформах таких событий нет, и обёртка ничего не делает.
class _SystemBackSwipe extends StatefulWidget {
  const _SystemBackSwipe({required this.route, required this.child});

  final PageRoute<dynamic> route;
  final Widget child;

  @override
  State<_SystemBackSwipe> createState() => _SystemBackSwipeState();
}

class _SystemBackSwipeState extends State<_SystemBackSwipe> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    // Кнопка «Назад» и экраны, которые сами решают, закрываться ли (панель эмодзи, выбор), — обычным путём.
    if (backEvent.isButtonEvent || !widget.route.isCurrent || !widget.route.popGestureEnabled) return false;
    widget.route.handleStartBackGesture(progress: 1 - backEvent.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) =>
      widget.route.handleUpdateBackGestureProgress(progress: 1 - backEvent.progress);

  @override
  void handleCancelBackGesture() => widget.route.handleCancelBackGesture();

  @override
  void handleCommitBackGesture() => widget.route.handleCommitBackGesture();

  @override
  Widget build(BuildContext context) => widget.child;
}
