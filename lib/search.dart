import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'conversation.dart';
import 'home.dart';
import 'icons.dart';
import 'widgets.dart';

/// Поле поиска на главной. Нажатие — поле перелетает наверх экрана поиска.
class SearchField extends StatelessWidget {
  const SearchField({super.key, this.controller, this.autofocus = false, this.onTap, this.onChanged});

  final TextEditingController? controller;
  final bool autofocus;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Hero(
      tag: 'search',
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Icon24(Ic.search, size: 20, color: p.text2),
            const SizedBox(width: 8),
            Expanded(
              child: onTap != null
                  ? Semantics(
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onTap,
                        child: Align(alignment: Alignment.centerLeft, child: Text('Поиск', style: TextStyle(fontSize: 15, color: p.text2))),
                      ),
                    )
                  : TextField(
                      controller: controller,
                      autofocus: autofocus,
                      onChanged: onChanged,
                      textInputAction: TextInputAction.search,
                      style: TextStyle(fontSize: 15, color: p.text),
                      cursorColor: p.text,
                      decoration: InputDecoration.collapsed(hintText: 'Поиск', hintStyle: TextStyle(color: p.text2)),
                    ),
            ),
            if (controller != null && controller!.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  controller!.clear();
                  onChanged?.call('');
                },
                child: Icon24(Ic.close, size: 18, color: p.text2),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Поиск по чатам и сообщениям. Пустой — недавние собеседники.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.chats});

  final List<ChatPreview> chats;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _open(ChatPreview c) => Navigator.of(context).push(slideRoute(ConversationScreen(chat: c)));

  /// Совпадение выделено цветом акцента.
  TextSpan _mark(String text, Color base, Color hit) {
    final q = _q.text.trim().toLowerCase(), i = text.toLowerCase().indexOf(q);
    if (q.isEmpty || i < 0) return TextSpan(text: text, style: TextStyle(color: base));
    // Длинное сообщение начинается чуть раньше совпадения, чтобы оно было видно.
    final from = i > 24 ? i - 16 : 0;
    return TextSpan(style: TextStyle(color: base), children: [
      if (from > 0) const TextSpan(text: '…'),
      TextSpan(text: text.substring(from, i)),
      TextSpan(text: text.substring(i, i + q.length), style: TextStyle(color: hit, fontWeight: FontWeight.w600)),
      TextSpan(text: text.substring(i + q.length)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, q = _q.text.trim().toLowerCase();
    final chats = [for (final c in widget.chats) if (q.isNotEmpty && c.name.toLowerCase().contains(q)) c];
    final msgs = [
      if (q.isNotEmpty)
        for (final c in widget.chats)
          for (final m in searchableMessages(c))
            if (m.text.toLowerCase().contains(q)) (c, m),
    ];
    Widget header(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 6),
          child: Text(s, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
        );
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 4, 6),
            child: Row(children: [
              Expanded(child: SearchField(controller: _q, autofocus: true, onChanged: (_) => setState(() {}))),
              QuietButton('Отмена', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: q.isEmpty
                  ? ListView(key: const ValueKey('recent'), children: [
                      header('Недавние'),
                      SizedBox(
                        height: 92,
                        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
                          for (final c in widget.chats.where((c) => !c.saved).take(6))
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _open(c),
                              child: SizedBox(
                                width: 72,
                                child: Column(children: [
                                  const SizedBox(height: 4),
                                  Avatar(c.initials, size: 54, online: c.online, plus: c.plus),
                                  const SizedBox(height: 6),
                                  Text(c.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.text)),
                                ]),
                              ),
                            ),
                        ]),
                      ),
                    ])
                  : chats.isEmpty && msgs.isEmpty
                      ? Center(
                          key: const ValueKey('none'),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon24(Ic.search, size: 40, color: p.line2, stroke: 1.4),
                            const SizedBox(height: 12),
                            Text('Ничего не нашлось', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text)),
                            const SizedBox(height: 4),
                            Text('Попробуйте другое слово', style: TextStyle(fontSize: 14, color: p.text2)),
                          ]),
                        )
                      : ListView(key: const ValueKey('results'), padding: const EdgeInsets.only(bottom: 24), children: [
                          if (chats.isNotEmpty) header('Чаты'),
                          for (final c in chats)
                            _Result(
                              avatar: Avatar(c.initials, size: 44, online: c.online, icon: c.saved ? Ic.bookmark : null),
                              title: _mark(c.name, p.text, p.acc),
                              subtitle: TextSpan(text: c.group ? 'группа' : c.online ? 'в сети' : 'чат', style: TextStyle(color: p.text2)),
                              onTap: () => _open(c),
                            ),
                          if (msgs.isNotEmpty) header('Сообщения'),
                          for (final (c, m) in msgs)
                            _Result(
                              avatar: Avatar(c.initials, size: 44, icon: c.saved ? Ic.bookmark : null),
                              title: TextSpan(text: c.name, style: TextStyle(color: p.text)),
                              trailing: m.time,
                              subtitle: _mark(m.text, p.text2, p.acc),
                              onTap: () => _open(c),
                            ),
                        ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.avatar, required this.title, required this.subtitle, required this.onTap, this.trailing});

  final Widget avatar;
  final TextSpan title, subtitle;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            avatar,
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text.rich(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                  if (trailing != null) Text(trailing!, style: TextStyle(fontSize: 13, color: p.text2)),
                ]),
                const SizedBox(height: 2),
                Text.rich(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
