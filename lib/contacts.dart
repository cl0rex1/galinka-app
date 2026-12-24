import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'appearance.dart';
import 'home.dart';
import 'empty.dart';
import 'icons.dart';
import 'live.dart';
import 'theme.dart';
import 'widgets.dart';

class Contact {
  const Contact(this.name, {this.online = false, this.seen = 'был(а) недавно', this.plus = false, this.id, this.username, this.bio = '', this.avatar});

  final String name, seen, bio;

  /// Номер на сервере; null — демо-контакт.
  final String? id, username;

  /// Номер фото на сервере.
  final String? avatar;
  final bool online, plus;

  String get initials => initialsOf(name);

  String get status => online ? 'в сети' : seen;

  ChatPreview get chat => ChatPreview(name, initials, '', '', online: online, plus: plus, avatar: avatar, person: id == null ? null : this);

  // Один и тот же человек из поиска и из чатов — один контакт.
  @override
  bool operator ==(Object other) => other is Contact && (id == null ? identical(this, other) : other.id == id);
  @override
  int get hashCode => id?.hashCode ?? name.hashCode;
}

/// Буквы на аватаре: по одной от первых двух слов, у одного слова — две первые.
String initialsOf(String name) {
  final w = name.split(RegExp(r'[\s,]+')).where((w) => w.isNotEmpty).toList();
  return (w.length > 1 ? w[0].characters.first + w[1].characters.first : w.isEmpty ? '?' : w[0].characters.take(2).string).toUpperCase();
}

// ponytail: демонстрационные контакты, пока клиент не подключён к серверу.
const demoContacts = [
  Contact('Антон Ким', seen: 'был(а) вчера'),
  Contact('Вера Лис', online: true),
  Contact('Денис Орлов', online: true),
  Contact('Илья Гром', seen: 'был(а) час назад'),
  Contact('Кирилл Белов'),
  Contact('Маша Соколова', online: true, plus: true),
  Contact('Неля'),
  Contact('Оля Жук', seen: 'была 5 минут назад'),
  Contact('Паша Дрёмов'),
  Contact('Рита Ким', online: true),
  Contact('Соня Мир', seen: 'была вчера'),
  Contact('Тимур Ахметов'),
];

/// Строка контакта; в режиме выбора справа — круглая отметка.
class ContactRow extends StatelessWidget {
  const ContactRow(this.c, {super.key, required this.onTap, this.selected, this.onCard = false, this.note, this.trailing});

  /// Пометка справа («владелец») и кнопка за ней.
  final String? note;
  final Widget? trailing;

  final Contact c;
  final VoidCallback? onTap;
  final bool onCard;

  /// null — без выбора.
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 60,
        child: Padding(
          padding: EdgeInsets.only(left: 16, right: trailing == null ? 16 : 4),
          child: Row(children: [
            Avatar(c.initials, photo: c.avatar, size: 42, online: c.online, plus: c.plus, onCard: onCard),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                Text(c.status, style: TextStyle(fontSize: 13, color: c.online ? p.acc : p.text2)),
              ]),
            ),
            if (note case final n?) Padding(padding: const EdgeInsets.only(left: 8), child: Text(n, style: TextStyle(fontSize: 13, color: p.text2))),
            ?trailing,
            if (selected != null)
              AnimatedContainer(
                duration: Motion.short,
                curve: Motion.screen,
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected! ? p.acc : Colors.transparent,
                  border: Border.all(color: selected! ? p.acc : p.line2, width: 1.5),
                ),
                child: AnimatedScale(
                  scale: selected! ? 1 : 0,
                  duration: Motion.medium,
                  curve: Motion.pop,
                  child: Icon24(Ic.sent, size: 16, color: p.onAcc, stroke: 2.4),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Контакты по алфавиту: буква — заголовок раздела.
List<Widget> contactSections(BuildContext context, List<Contact> list, Widget Function(Contact) row) {
  final p = context.pal, out = <Widget>[];
  String? letter;
  for (final c in [...list]..sort((a, b) => a.name.compareTo(b.name))) {
    if (c.name[0] != letter) {
      letter = c.name[0];
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
        child: Text(letter, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
      ));
    }
    out.add(row(c));
  }
  return out;
}

class ActionRow extends StatelessWidget {
  const ActionRow(this.icon, this.label, {super.key, required this.onTap});

  final String icon, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.acc.withValues(alpha: .14), shape: BoxShape.circle),
              child: Icon24(icon, size: 22, color: p.acc),
            ),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.acc)),
          ]),
        ),
      ),
    );
  }
}

/// Вкладка «Контакты».
class ContactsView extends StatelessWidget {
  const ContactsView({super.key, required this.onOpen, required this.onNewGroup});

  final ValueChanged<ChatPreview> onOpen;
  final VoidCallback onNewGroup;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, all = Live.i?.contacts ?? demoContacts, online = all.where((c) => c.online).length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 110),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 2),
          child: SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Контакты', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -.6, color: p.text)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Text('${plural(all.length, 'контакт', 'контакта', 'контактов')}, $online в сети', style: TextStyle(fontSize: 14, color: p.text2)),
        ),
        ActionRow(Ic.group, 'Новая группа', onTap: onNewGroup),
        if (all.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 64),
            child: EmptyState(Figure.chat, 'Здесь будут ваши собеседники', sub: 'Найдите человека через «Новый чат»'),
          ),
        ...contactSections(context, all, (c) => ContactRow(c, onTap: () => onOpen(c.chat))),
      ],
    );
  }
}

/// Шторка «Новый чат»: контакт открывает переписку, «Новая группа» — выбор участников и название.
Future<void> showNewChat(BuildContext context, {required ValueChanged<ChatPreview> onOpen, bool group = false}) {
  return showGlassSheet<void>(context, scroll: true, safe: true, builder: (_) => FractionallySizedBox(heightFactor: .92, child: _NewChat(onOpen: onOpen, group: group)),
  );
}

/// Кого добавить в группу; [except] в ней уже есть. null — передумали.
Future<List<Contact>?> pickPeople(BuildContext context, {required List<Contact> except}) =>
    showGlassSheet<List<Contact>>(context, scroll: true, safe: true, builder: (_) => FractionallySizedBox(heightFactor: .92, child: _NewChat(onOpen: (_) {}, group: true, except: except)));

class _NewChat extends StatefulWidget {
  const _NewChat({required this.onOpen, required this.group, this.except});

  final ValueChanged<ChatPreview> onOpen;
  final bool group;

  /// Выбор для уже созданной группы: без названия, выбранные возвращаются тому, кто открыл.
  final List<Contact>? except;

  @override
  State<_NewChat> createState() => _NewChatState();
}

class _NewChatState extends State<_NewChat> {
  late bool _group = widget.group;
  bool _naming = false;
  final _picked = <Contact>[];
  final _name = TextEditingController();
  String _query = '';

  /// Найденные на сервере; пустой запрос показывает своих собеседников.
  List<Contact> _people = const [];
  Timer? _typed;
  bool _busy = false;

  void _search(String v) {
    setState(() => _query = v.trim());
    final live = Live.i;
    if (live == null) return;
    _typed?.cancel();
    _typed = Timer(const Duration(milliseconds: 250), () async {
      final q = _query;
      final found = await live.people(q).catchError((_) => const <Contact>[]);
      if (mounted && q == _query) setState(() => _people = found);
    });
  }

  @override
  void dispose() {
    _typed?.cancel();
    _name.dispose();
    super.dispose();
  }

  Future<void> _join(String token) async {
    final live = Live.i;
    if (live == null || _busy) return;
    _busy = true;
    try {
      final chat = await live.join(token);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onOpen(chat);
    } on ApiError catch (e) {
      if (mounted) showToast(context, e.message, icon: Ic.info);
    } finally {
      _busy = false;
    }
  }

  Future<void> _create() async {
    final name = _name.text.trim().isEmpty ? _picked.map((c) => c.name.split(' ').first).join(', ') : _name.text.trim();
    if (Live.i case final live?) {
      if (_busy) return;
      _busy = true;
      try {
        final chat = await live.group(name.characters.take(70).string, _picked);
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onOpen(chat);
      } on ApiError catch (e) {
        if (mounted) showToast(context, e.message, icon: Ic.info);
      } finally {
        _busy = false;
      }
      return;
    }
    Navigator.of(context).pop();
    widget.onOpen(ChatPreview(name, initialsOf(name), 'Вы создали группу', 'сейчас', group: true, fresh: true, members: _picked.length + 1));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final q = _query.toLowerCase();
    final own = (Live.i?.contacts ?? demoContacts).where((c) => c.name.toLowerCase().contains(q) || (c.username ?? '').contains(q));
    final shown = {...own, if (_query.isNotEmpty) ..._people}.where((c) => !(widget.except?.contains(c) ?? false)).toList();
    final adding = widget.except != null;
    final title = adding ? 'Кого добавить' : !_group ? 'Новый чат' : _naming ? 'Название группы' : 'Участники';
    return Column(children: [
      const SizedBox(height: 8),
      Container(width: 36, height: 4, decoration: BoxDecoration(color: p.line2, borderRadius: BorderRadius.circular(2))),
      SizedBox(
        height: 56,
        child: Row(children: [
          SizedBox(
            width: 96,
            child: QuietButton(
              _group && !adding ? 'Назад' : 'Отмена',
              onTap: () => _naming
                  ? setState(() => _naming = false)
                  : _group && !widget.group
                      ? setState(() {
                          _group = false;
                          _picked.clear();
                        })
                      : Navigator.of(context).pop(),
            ),
          ),
          Expanded(child: Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text))),
          SizedBox(
            width: 96,
            child: !_group
                ? null
                : TextButton(
                    onPressed: _picked.isEmpty ? null : () => adding ? Navigator.of(context).pop(_picked) : _naming ? _create() : setState(() => _naming = true),
                    style: TextButton.styleFrom(foregroundColor: p.acc, disabledForegroundColor: p.text2, splashFactory: NoSplash.splashFactory),
                    child: Text(adding ? 'Добавить' : _naming ? 'Создать' : 'Далее', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
          ),
        ]),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: Motion.medium,
          switchInCurve: Motion.screen,
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(.06, 0), end: Offset.zero).animate(a), child: c),
          ),
          child: _naming ? _nameStep(p) : _list(p, shown),
        ),
      ),
    ]);
  }

  Widget _nameStep(Palette p) => ListView(key: const ValueKey('name'), padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.acc.withValues(alpha: .14), shape: BoxShape.circle),
            child: Icon24(Ic.group, size: 28, color: p.acc),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: _name,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _create(),
              style: TextStyle(fontSize: 17, color: p.text),
              decoration: InputDecoration(
                hintText: 'Название',
                hintStyle: TextStyle(color: p.text2),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.line2)),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.acc, width: 2)),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 24),
        Text(participants(_picked.length),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
        const SizedBox(height: 4),
        for (final c in _picked)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Avatar(c.initials, photo: c.avatar, size: 36),
              const SizedBox(width: 12),
              Text(c.name, style: TextStyle(fontSize: 15, color: p.text)),
            ]),
          ),
      ]);

  Widget _list(Palette p, List<Contact> shown) => Column(key: const ValueKey('list'), children: [
        // Выбранные — чипы над поиском; крестик убирает.
        AnimatedSize(
          duration: Motion.short,
          curve: Motion.screen,
          alignment: Alignment.topCenter,
          child: _picked.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final c in _picked)
                      InputChip(
                        label: Text(c.name.split(' ').first),
                        avatar: Avatar(c.initials, photo: c.avatar, size: 24),
                        onDeleted: () => setState(() => _picked.remove(c)),
                        deleteIcon: Icon24(Ic.close, size: 16, color: p.text2),
                        backgroundColor: p.bubbleIn,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        labelStyle: TextStyle(color: p.text, fontSize: 14),
                      ),
                  ]),
                ),
        ),
        Container(
          height: 40,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Icon24(Ic.search, size: 20, color: p.text2),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                onChanged: _search,
                style: TextStyle(fontSize: 15, color: p.text),
                decoration: InputDecoration.collapsed(hintText: Live.i == null ? 'Поиск по контактам' : _group ? 'Имя или логин' : 'Имя, логин или ссылка', hintStyle: TextStyle(color: p.text2)),
              ),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            // Вставили ссылку-приглашение вместо имени — вступаем по ней.
            if (inviteToken(_query) case final token? when !_group)
              ActionRow(Ic.link, 'Вступить в группу по ссылке', onTap: () => _join(token))
            else if (shown.isEmpty && (_query.isNotEmpty || widget.except != null))
              Padding(
                padding: const EdgeInsets.only(top: 48),
                child: EmptyState(Figure.search, _query.isEmpty ? 'Найдите человека' : 'Никого не нашлось', sub: _query.length < 2 ? 'Введите имя или логин' : 'Проверьте, как написаны имя или логин'),
              ),
            if (!_group && _query.isEmpty) ActionRow(Ic.group, 'Новая группа', onTap: () => setState(() => _group = true)),
            ...contactSections(
              context,
              shown,
              (c) => ContactRow(
                c,
                selected: _group ? _picked.contains(c) : null,
                onTap: () {
                  if (!_group) {
                    Navigator.of(context).pop();
                    return widget.onOpen(c.chat);
                  }
                  setState(() => _picked.contains(c) ? _picked.remove(c) : _picked.add(c));
                },
              ),
            ),
          ]),
        ),
      ]);
}
