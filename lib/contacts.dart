import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'home.dart';
import 'icons.dart';
import 'theme.dart';
import 'widgets.dart';

class Contact {
  const Contact(this.name, {this.online = false, this.seen = 'был(а) недавно', this.plus = false});

  final String name, seen;
  final bool online, plus;

  String get initials {
    final w = name.split(' ');
    return (w.length > 1 ? w[0][0] + w[1][0] : name.substring(0, 2)).toUpperCase();
  }

  String get status => online ? 'в сети' : seen;

  ChatPreview get chat => ChatPreview(name, initials, '', '', online: online, plus: plus);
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
  const ContactRow(this.c, {super.key, required this.onTap, this.selected});

  final Contact c;
  final VoidCallback onTap;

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
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Avatar(c.initials, size: 42, online: c.online, plus: c.plus),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                Text(c.status, style: TextStyle(fontSize: 13, color: c.online ? p.acc : p.text2)),
              ]),
            ),
            if (selected != null)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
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
                  duration: const Duration(milliseconds: 260),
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
    final p = context.pal, online = demoContacts.where((c) => c.online).length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 110),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 2),
          child: SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Контакты', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.6, color: p.text)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Text('${demoContacts.length} контактов, $online в сети', style: TextStyle(fontSize: 14, color: p.text2)),
        ),
        ActionRow(Ic.group, 'Новая группа', onTap: onNewGroup),
        ActionRow(Ic.invite, 'Пригласить друзей', onTap: () {}),
        ...contactSections(context, demoContacts, (c) => ContactRow(c, onTap: () => onOpen(c.chat))),
      ],
    );
  }
}

/// Шторка «Новый чат»: контакт открывает переписку, «Новая группа» — выбор участников и название.
Future<void> showNewChat(BuildContext context, {required ValueChanged<ChatPreview> onOpen, bool group = false}) {
  final p = context.pal;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: p.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => FractionallySizedBox(heightFactor: .92, child: _NewChat(onOpen: onOpen, group: group)),
  );
}

class _NewChat extends StatefulWidget {
  const _NewChat({required this.onOpen, required this.group});

  final ValueChanged<ChatPreview> onOpen;
  final bool group;

  @override
  State<_NewChat> createState() => _NewChatState();
}

class _NewChatState extends State<_NewChat> {
  late bool _group = widget.group;
  bool _naming = false;
  final _picked = <Contact>[];
  final _name = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim().isEmpty ? _picked.map((c) => c.name.split(' ').first).join(', ') : _name.text.trim();
    final words = name.split(RegExp(r'[\s,]+')).where((w) => w.isNotEmpty).toList();
    final initials = (words.length > 1 ? words[0][0] + words[1][0] : name.substring(0, 2)).toUpperCase();
    Navigator.of(context).pop();
    widget.onOpen(ChatPreview(name, initials, 'Вы создали группу', 'сейчас', group: true, fresh: true, members: _picked.length + 1));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shown = demoContacts.where((c) => c.name.toLowerCase().contains(_query.toLowerCase())).toList();
    final title = !_group ? 'Новый чат' : _naming ? 'Название группы' : 'Участники';
    return Column(children: [
      const SizedBox(height: 8),
      Container(width: 36, height: 4, decoration: BoxDecoration(color: p.line2, borderRadius: BorderRadius.circular(2))),
      SizedBox(
        height: 56,
        child: Row(children: [
          SizedBox(
            width: 96,
            child: QuietButton(
              _group ? 'Назад' : 'Отмена',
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
                    onPressed: _picked.isEmpty ? null : () => _naming ? _create() : setState(() => _naming = true),
                    style: TextButton.styleFrom(foregroundColor: p.acc, disabledForegroundColor: p.text2, splashFactory: NoSplash.splashFactory),
                    child: Text(_naming ? 'Создать' : 'Далее', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
          ),
        ]),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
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
        Text('${_picked.length} участник${_picked.length == 1 ? '' : _picked.length < 5 ? 'а' : 'ов'}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
        const SizedBox(height: 4),
        for (final c in _picked)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Avatar(c.initials, size: 36),
              const SizedBox(width: 12),
              Text(c.name, style: TextStyle(fontSize: 15, color: p.text)),
            ]),
          ),
      ]);

  Widget _list(Palette p, List<Contact> shown) => Column(key: const ValueKey('list'), children: [
        // Выбранные — чипы над поиском; крестик убирает.
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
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
                        avatar: Avatar(c.initials, size: 24),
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
                onChanged: (v) => setState(() => _query = v),
                style: TextStyle(fontSize: 15, color: p.text),
                decoration: InputDecoration.collapsed(hintText: 'Поиск по контактам', hintStyle: TextStyle(color: p.text2)),
              ),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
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
