import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'appearance.dart';
import 'contacts.dart';
import 'conversation.dart';
import 'home.dart';
import 'empty.dart';
import 'icons.dart';
import 'live.dart';
import 'theme.dart';
import 'widgets.dart';

/// Поле поиска на главной. Нажатие — поле перелетает наверх экрана поиска.
class SearchField extends StatelessWidget {
  const SearchField({super.key, this.controller, this.autofocus = false, this.onTap, this.onChanged, this.hint = 'Поиск'});

  final String hint;

  final TextEditingController? controller;
  final bool autofocus;
  /// Нажатие с точкой касания: из неё раскрывается экран поиска.
  final void Function(Offset at)? onTap;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Hero(
      tag: 'search',
      child: Material(
        type: MaterialType.transparency,
        // На главной поле — кнопка, и нажимается целиком, вместе с лупой и краями.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onTap == null ? null : (d) => onTap!(d.globalPosition),
          child: Container(
          height: 44,
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            Icon24(Ic.search, size: 20, color: p.text2),
            const SizedBox(width: 8),
            Expanded(
              child: onTap != null
                  ? Semantics(
                      button: true,
                      child: Align(alignment: Alignment.centerLeft, child: Text('Поиск', style: TextStyle(fontSize: 15, color: p.text2))),
                    )
                  : TextField(
                      controller: controller,
                      autofocus: autofocus,
                      onChanged: onChanged,
                      textInputAction: TextInputAction.search,
                      // «Найти» на клавиатуре убирает её: результаты уже на экране.
                      onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                      style: TextStyle(fontSize: 15, color: p.text),
                      cursorColor: p.text,
                      decoration: InputDecoration.collapsed(hintText: hint, hintStyle: TextStyle(color: p.text2)),
                    ),
            ),
            if (controller != null && controller!.text.isNotEmpty)
              Semantics(
                button: true,
                label: 'Очистить',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    controller!.clear();
                    onChanged?.call('');
                  },
                  // Цель 48 × 44: значок мелкий, палец — нет.
                  child: SizedBox(width: 48, height: 44, child: Center(child: Icon24(Ic.close, size: 18, color: p.text2))),
                ),
              ),
          ]),
        ),
        ),
      ),
    );
  }
}

/// Для поиска регистр и «ё» не важны: «ЕЛКА» находит «ёлка».
String fold(String s) => s.toLowerCase().replaceAll('ё', 'е');

/// Поиск по чатам, людям и сообщениям. Пустой — недавние собеседники и запросы.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.chats, required this.onOpen, this.messages});

  final List<ChatPreview> chats;

  /// Поиск внутри одного чата: его лента целиком, включая новое за этот сеанс.
  final List<Msg>? messages;
  bool get inChat => messages != null;

  /// Открыть чат: новый собеседник встаёт в список чатов, [focus] — к какому сообщению доехать.
  final void Function(ChatPreview chat, {Msg? focus}) onOpen;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  static const _recentKey = 'search_recent';
  final _prefs = SharedPreferencesAsync();
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    _prefs.getStringList(_recentKey).then((v) => mounted && v != null ? setState(() => _recent = v) : null, onError: (_) {});
  }

  @override
  void dispose() {
    _typed?.cancel();
    _q.dispose();
    super.dispose();
  }

  /// Запрос, по которому что-то открыли, встаёт первым в «Вы искали».
  void _remember() {
    final q = _q.text.trim();
    if (q.isEmpty) return;
    _recent = [q, ..._recent.where((r) => fold(r) != fold(q))].take(8).toList();
    _prefs.setStringList(_recentKey, _recent).catchError((_) {});
  }

  void _open(ChatPreview c, {Msg? focus}) {
    _remember();
    widget.onOpen(c, focus: focus);
  }

  // Находки сервера: люди и сообщения. Чаты ищутся в уже загруженном списке.
  Timer? _typed;
  List<Contact> _people = const [];
  List<(ChatPreview, Msg)> _found = const [];
  bool _asking = false;
  String _asked = '';
  String? _failed;

  void _ask() {
    final live = Live.i, q = _q.text.trim();
    setState(() {});
    if (live == null || q == _asked) return;
    _asked = q;
    _asking = q.length >= 2;
    _typed?.cancel();
    if (!_asking) {
      _people = const [];
      _found = const [];
      _failed = null;
      return;
    }
    _typed = Timer(const Duration(milliseconds: 250), () async {
      List<Contact> people = const [];
      List<(ChatPreview, Msg)> found = const [];
      String? failed;
      try {
        if (widget.inChat) {
          final c = widget.chats.single, got = await live.history(c.id!, q: q);
          found = [for (final m in got.msgs.reversed) (c, m)];
        } else {
          // Без связи людей не найти, но сообщения есть в базе на устройстве.
          final who = live.people(q).catchError((Object _) => const <Contact>[], test: (e) => e is ApiError && e.status == 0);
          (people, found) = await (who, live.search(q)).wait;
        }
      } on ApiError catch (e) {
        failed = e.message;
      } on ParallelWaitError {
        failed = 'Поиск не удался. Проверьте интернет и попробуйте ещё раз.';
      }
      if (!mounted || q != _asked) return;
      setState(() {
        _people = people;
        _found = found;
        _failed = failed;
        _asking = false;
      });
    });
  }

  void _query(String q) {
    _q.value = TextEditingValue(text: q, selection: TextSelection.collapsed(offset: q.length));
    _ask();
  }

  /// Совпадение выделено цветом акцента.
  TextSpan _mark(String text, Color base, Color hit) {
    final q = fold(_q.text.trim()), i = fold(text).indexOf(q);
    // ponytail: индексы общие у текста и его свёртки — верно, пока свёртка не меняет длину (русский и латиница).
    if (q.isEmpty || i < 0) return TextSpan(text: text, style: TextStyle(color: base));
    // Длинное сообщение начинается чуть раньше совпадения, чтобы оно было видно.
    final from = i > 24 ? i - 16 : 0;
    return TextSpan(style: TextStyle(color: base), children: [
      if (from > 0) const TextSpan(text: '…'),
      TextSpan(text: text.substring(from, i)),
      // Подложка, а не только цвет: в одноцветной теме акцент совпадает с цветом текста.
      TextSpan(text: text.substring(i, i + q.length), style: TextStyle(color: hit, fontWeight: FontWeight.w600, backgroundColor: hit.withValues(alpha: .22))),
      TextSpan(text: text.substring(i + q.length)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, q = fold(_q.text.trim());
    final inChat = widget.inChat;
    final chats = [for (final c in widget.chats) if (!inChat && q.isNotEmpty && fold(c.name).contains(q)) c];
    // Люди из контактов, с кем ещё нет чата в найденном.
    final people = [
      for (final k in Live.i == null ? demoContacts : _people)
        if (!inChat && q.isNotEmpty && (k.id != null || fold(k.name).contains(q)) && !chats.any((c) => k.id == null ? c.name == k.name : c.person?.id == k.id)) k,
    ];
    final msgs = [
      if (q.isNotEmpty && Live.i != null) ..._found
      else if (q.isNotEmpty)
        for (final c in widget.chats)
          for (final m in (widget.messages ?? demoMessages(c)).reversed)
            if (fold(m.text).contains(q)) (c, m),
    ];
    String about(ChatPreview c) => c.saved
        ? 'заметки для себя'
        : c.group
        ? participants(c.members)
        : c.online
        ? 'в сети'
        : c.person?.seen ?? demoContacts.where((k) => k.name == c.name).firstOrNull?.seen ?? 'был(а) недавно';
    String? author(ChatPreview c, Msg m) => m.out ? 'Вы' : c.group ? m.author : null;
    Widget header(String s, {Widget? action}) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 6),
          child: Row(children: [
            Expanded(child: Text(s, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2))),
            ?action,
          ]),
        );
    final count = chats.length + people.length + msgs.length;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 4, 6),
            child: Row(children: [
              Expanded(
                child: SearchField(controller: _q, autofocus: true, hint: inChat ? 'Поиск в чате' : 'Поиск', onChanged: (_) => _ask()),
              ),
              // «Отмена» въезжает справа вслед за полем, которое сжимается и уступает ей место.
              Builder(builder: (context) {
                final a = CurvedAnimation(parent: ModalRoute.of(context)!.animation!, curve: const Interval(.3, 1, curve: Motion.screen));
                return SlideTransition(
                  position: Tween(begin: const Offset(.6, 0), end: Offset.zero).animate(a),
                  child: QuietButton('Отмена', onTap: () => Navigator.of(context).pop()),
                );
              }),
            ]),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.fast,
              child: q.isEmpty
                  ? ListView(key: const ValueKey('recent'), children: [
                      if (!inChat) header('Недавние'),
                      if (!inChat) SizedBox(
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
                                  Avatar(c.initials, photo: c.avatar, size: 54, online: c.online, plus: c.plus),
                                  const SizedBox(height: 6),
                                  Text(c.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.text)),
                                ]),
                              ),
                            ),
                        ]),
                      ),
                      if (_recent.isNotEmpty) ...[
                        header(
                          'Вы искали',
                          action: QuietButton('Очистить', onTap: () {
                            setState(() => _recent = const []);
                            _prefs.remove(_recentKey).catchError((_) {});
                          }),
                        ),
                        for (final r in _recent)
                          InkWell(
                            onTap: () => _query(r),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              child: Row(children: [
                                Icon24(Ic.search, size: 18, color: p.text2),
                                const SizedBox(width: 14),
                                Expanded(child: Text(r, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: p.text))),
                              ]),
                            ),
                          ),
                      ],
                    ])
                  : count == 0 && _asking
                      ? const SizedBox.expand(key: ValueKey('asking'))
                  : count == 0
                      ? Center(
                          key: const ValueKey('none'),
                          child: EmptyState(
                            Figure.search,
                            _failed == null ? 'Ничего не нашлось' : 'Не получилось поискать',
                            sub: _failed ?? (inChat ? 'В этом чате таких слов нет. Попробуйте другое слово' : 'Ищем по чатам, людям и тексту сообщений. Попробуйте другое слово'),
                          ),
                        )
                      : ListView(
                          key: const ValueKey('results'),
                          padding: const EdgeInsets.only(bottom: 24),
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          children: [
                          if (chats.isNotEmpty) header('Чаты'),
                          for (final c in chats)
                            _Result(
                              avatar: Avatar(c.initials, photo: c.avatar, size: 44, online: c.online, icon: c.saved ? Ic.bookmark : null),
                              title: _mark(c.name, p.text, p.acc),
                              subtitle: TextSpan(text: about(c), style: TextStyle(color: p.text2)),
                              onTap: () => _open(c),
                            ),
                          if (people.isNotEmpty) header('Люди'),
                          for (final k in people)
                            _Result(
                              avatar: Avatar(k.initials, photo: k.avatar, size: 44, online: k.online, plus: k.plus),
                              title: _mark(k.name, p.text, p.acc),
                              subtitle: TextSpan(text: k.status, style: TextStyle(color: p.text2)),
                              onTap: () => _open(k.chat),
                            ),
                          if (msgs.isNotEmpty) header('Сообщения'),
                          for (final (c, m) in msgs)
                            _Result(
                              avatar: Avatar(c.initials, photo: c.avatar, size: 44, icon: c.saved ? Ic.bookmark : null),
                              title: TextSpan(text: c.name, style: TextStyle(color: p.text)),
                              trailing: m.time,
                              subtitle: TextSpan(children: [
                                if (author(c, m) case final a?) TextSpan(text: '$a: ', style: TextStyle(color: p.text)),
                                _mark(m.text, p.text2, p.acc),
                              ]),
                              onTap: () => _open(c, focus: m),
                            ),
                          ],
                        ),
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
