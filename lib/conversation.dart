import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'home.dart';
import 'icons.dart';
import 'message_menu.dart';
import 'theme.dart';

class Msg {
  const Msg(this.text, this.time, {this.author, this.read = false, this.reply});

  final String text, time;

  /// null — своё сообщение.
  final String? author;
  final bool read;

  /// На что отвечает это сообщение.
  final Msg? reply;
  bool get out => author == null;
}

// ponytail: демонстрационная переписка, пока клиент не подключён к серверу.
const _group = [
  Msg('@кирилл, захвати гитару!', '20:12', author: 'Маша'),
  Msg('Закат с балкона, пока ждём', '20:14', author: 'Маша'),
  Msg('Уже в чехле, выезжаю через десять минут', '20:19', read: true),
  Msg('Шашлык с меня', '20:30', author: 'Денис'),
  Msg('Калину соберём заодно', '20:31', author: 'Денис'),
  Msg('Беру угли', '20:33', read: true),
];
const _private = [
  Msg('Привет! Как ты?', '18:02', author: 'они'),
  Msg('Привет, всё хорошо', '18:05', read: true),
  Msg('Увидимся в субботу?', '18:07', author: 'они'),
];

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key, required this.chat});

  final ChatPreview chat;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  late final _msgs = [
    ...(widget.chat.group
        ? _group
        : widget.chat.saved
        ? const [Msg('Купить зерновой кофе', '19:10')]
        : _private),
  ];
  final _list = GlobalKey<AnimatedListState>();
  final _input = TextEditingController();
  final _focus = FocusNode();
  Msg? _reply;
  final _reactions = <Msg, String>{};
  late String? _pin = widget.chat.group ? 'сбор в 20:00 на Лесной, 14' : null;

  /// Долгое нажатие или правая кнопка мыши: меню над размытой лентой.
  Future<void> _menu(BuildContext bubbleContext, Msg m, Widget bubble) async {
    HapticFeedback.mediumImpact();
    final box = bubbleContext.findRenderObject()! as RenderBox;
    final pick = await Navigator.of(context).push(messageMenuRoute(
      rect: box.localToGlobal(Offset.zero) & box.size,
      bubble: bubble,
      out: m.out,
      inset: widget.chat.group ? 40 : 0,
      pinned: _pin == m.text,
      reaction: _reactions[m],
    ));
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'reply':
        _replyTo(m);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.text));
        if (mounted) _toast('Скопировано');
      case 'pin':
        setState(() => _pin = _pin == m.text ? null : m.text);
      case 'delete':
        _delete(m);
      default:
        setState(() => _reactions[m] == pick ? _reactions.remove(m) : _reactions[m] = pick);
    }
  }

  void _toast(String text) {
    final p = context.pal;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text, textAlign: TextAlign.center, style: TextStyle(color: p.bg, fontWeight: FontWeight.w500)),
        backgroundColor: p.text,
        behavior: SnackBarBehavior.floating,
        shape: const StadiumBorder(),
        margin: EdgeInsets.fromLTRB(MediaQuery.sizeOf(context).width / 2 - 80, 0, MediaQuery.sizeOf(context).width / 2 - 80, 84),
        duration: const Duration(milliseconds: 1400),
      ));
  }

  void _delete(Msg m) {
    final i = _msgs.indexOf(m), fromNewest = _msgs.length - 1 - i, group = widget.chat.group;
    _msgs.removeAt(i);
    _reactions.remove(m);
    if (_reply == m) _reply = null;
    _list.currentState!.removeItem(
      fromNewest,
      (_, a) => SizeTransition(
        sizeFactor: CurvedAnimation(parent: a, curve: Motion.screen),
        child: FadeTransition(
          opacity: a,
          child: Padding(padding: const EdgeInsets.only(top: 3), child: _Bubble(m, group: group, runStart: false, runEnd: true, quoteFrom: m.reply == null ? null : _who(m.reply!))),
        ),
      ),
      duration: const Duration(milliseconds: 320),
    );
    setState(() {});
  }

  String _who(Msg m) => m.out
      ? 'Вы'
      : widget.chat.group
      ? m.author!
      : widget.chat.name;

  void _replyTo(Msg m) {
    setState(() => _reply = m);
    _focus.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final now = TimeOfDay.now();
    _msgs.add(Msg(text, '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}', reply: _reply));
    _list.currentState!.insertItem(0, duration: const Duration(milliseconds: 380));
    _reply = null;
    _input.clear(); // поле очищается сразу: очередь не ждёт сети
    _focus.requestFocus();
    setState(() {});
  }

  Msg? _at(int fromNewest) => fromNewest >= 0 && fromNewest < _msgs.length ? _msgs[_msgs.length - 1 - fromNewest] : null;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, c = widget.chat;
    final status = c.status != null && c.status!.contains('печатает')
        ? Text(
            c.status!,
            style: TextStyle(fontSize: 13, color: p.text2, fontStyle: FontStyle.italic),
          )
        : Text(
            c.group
                ? '14 участников'
                : c.online
                ? 'в сети'
                : 'был недавно',
            style: TextStyle(fontSize: 13, color: !c.group && c.online ? p.acc : p.text2),
          );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Шапка
            Container(
              height: 60,
              padding: const EdgeInsets.only(left: 4, right: 4),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.line, width: .5)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Назад',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon24(Ic.back, color: p.text),
                  ),
                  Avatar(c.initials, size: 40, icon: c.saved ? Ic.bookmark : null),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text),
                        ),
                        if (!c.saved) status,
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Поиск',
                    onPressed: () {},
                    icon: Icon24(Ic.search, color: p.text2),
                  ),
                  IconButton(
                    tooltip: 'Ещё',
                    onPressed: () {},
                    icon: Icon24(Ic.more, color: p.text2),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Motion.screen,
              alignment: Alignment.topCenter,
              child: _pin == null
                  ? const SizedBox(width: double.infinity)
                  : Container(
                height: 44,
                padding: const EdgeInsets.only(left: 16, right: 4),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.line, width: .5)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 2,
                      height: 28,
                      decoration: BoxDecoration(color: p.acc, borderRadius: BorderRadius.circular(1)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Закреплено: ',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            TextSpan(text: _pin),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: p.text2),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Открепить',
                      onPressed: () => setState(() => _pin = null),
                      icon: Icon24(Ic.close, size: 20, color: p.text2),
                    ),
                  ],
                ),
              ),
            ),
            // Лента: новые сообщения снизу
            Expanded(
              child: AnimatedList(
                key: _list,
                reverse: true,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                initialItemCount: _msgs.length,
                itemBuilder: (context, i, animation) {
                  final m = _at(i)!, newer = _at(i - 1), older = _at(i + 1);
                  final runEnd = newer == null || newer.author != m.author, runStart = older == null || older.author != m.author;
                  final bubble = _SwipeReply(
                    onReply: () => _replyTo(m),
                    child: Builder(
                      builder: (bubbleContext) {
                        final b = _Bubble(
                          m,
                          group: c.group,
                          runStart: runStart,
                          runEnd: runEnd,
                          quoteFrom: m.reply == null ? null : _who(m.reply!),
                          reaction: _reactions[m],
                        );
                        return GestureDetector(
                          onLongPress: () => _menu(bubbleContext, m, b),
                          onSecondaryTap: () => _menu(bubbleContext, m, b),
                          child: b,
                        );
                      },
                    ),
                  );
                  final item = Column(
                    children: [
                      if (older == null) const _DatePill('Сегодня'),
                      Padding(
                        padding: EdgeInsets.only(top: runStart && older != null ? 12 : 3),
                        child: bubble,
                      ),
                    ],
                  );
                  // Новое сообщение поднимается из поля ввода и раздвигает ленту.
                  final a = CurvedAnimation(parent: animation, curve: Motion.screen);
                  return SizeTransition(
                    sizeFactor: a,
                    alignment: Alignment.topCenter,
                    child: FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, .5), end: Offset.zero).animate(a),
                        child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(a), alignment: Alignment.bottomRight, child: item),
                      ),
                    ),
                  );
                },
              ),
            ),
            // Поле ввода
            Container(
              padding: const EdgeInsets.fromLTRB(4, 8, 8, 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.line, width: .5)),
              ),
              child: Column(
                children: [
                  // Ответ: цитата над полем, крестик отменяет.
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Motion.screen,
                    alignment: Alignment.bottomCenter,
                    child: _reply == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(left: 12, bottom: 6),
                            child: Row(
                              children: [
                                Icon24(Ic.reply, size: 20, color: p.acc),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _Quote(_who(_reply!), _reply!.text, color: p.acc, textColor: p.text2),
                                ),
                                IconButton(
                                  tooltip: 'Не отвечать',
                                  onPressed: () => setState(() => _reply = null),
                                  icon: Icon24(Ic.close, size: 20, color: p.text2),
                                ),
                              ],
                            ),
                          ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Вложение',
                        onPressed: () {},
                        icon: Icon24(Ic.clip, color: p.text2),
                      ),
                      Expanded(
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.only(left: 16, right: 4),
                          decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(22)),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _input,
                                  focusNode: _focus,
                                  minLines: 1,
                                  maxLines: 5,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: (_) => _send(),
                                  style: TextStyle(fontSize: 15, color: p.text),
                                  cursorColor: p.text,
                                  decoration: InputDecoration.collapsed(
                                    hintText: 'Сообщение',
                                    hintStyle: TextStyle(color: p.text2),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Эмодзи',
                                onPressed: () {},
                                icon: Icon24(Ic.smile, color: p.text2),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _SendButton(hasText: _input.text.trim().isNotEmpty, onSend: _send),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Микрофон, пока поле пустое; стрелка отправки, когда есть текст. Значок меняется на месте.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.hasText, required this.onSend});

  final bool hasText;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      label: hasText ? 'Отправить' : 'Записать голосовое',
      child: GestureDetector(
        onTap: hasText ? onSend : null,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, a) => ScaleTransition(
              scale: a,
              child: FadeTransition(opacity: a, child: child),
            ),
            child: Icon24(hasText ? Ic.send : Ic.mic, key: ValueKey(hasText), color: p.onAcc, stroke: hasText ? 2.2 : 1.8),
          ),
        ),
      ),
    );
  }
}

class _DatePill extends StatelessWidget {
  const _DatePill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(12)),
      child: Text(
        label,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text2),
      ),
    );
  }
}

/// Цитата: черта цвета акцента, автор и первая строка.
class _Quote extends StatelessWidget {
  const _Quote(this.name, this.text, {required this.color, required this.textColor});

  final String name, text;
  final Color color, textColor;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 2,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1)),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
              ),
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: textColor),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Сообщение тянется влево — ответ. Порог отмечен щелчком и полной стрелкой; дальше порога тянется туже.
class _SwipeReply extends StatefulWidget {
  const _SwipeReply({required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<_SwipeReply> createState() => _SwipeReplyState();
}

class _SwipeReplyState extends State<_SwipeReply> with SingleTickerProviderStateMixin {
  static const _threshold = 56.0, _limit = 80.0;
  double _dx = 0, _from = 0;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(() => setState(() => _dx = _from * (1 - Motion.screen.transform(_back.value))));

  bool get _armed => _dx <= -_threshold;

  void _update(DragUpdateDetails d) {
    final was = _armed;
    setState(() => _dx = (_dx + d.primaryDelta! * (_armed ? .35 : 1)).clamp(-_limit, 0));
    if (_armed != was) HapticFeedback.selectionClick();
  }

  void _end([DragEndDetails? _]) {
    if (_armed) widget.onReply();
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, t = (-_dx / _threshold).clamp(0.0, 1.0);
    return GestureDetector(
      onHorizontalDragStart: (_) => _back.stop(),
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _end,
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          Positioned(
            right: 6,
            child: Opacity(
              opacity: t,
              child: Transform.scale(
                scale: .6 + .4 * t,
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _armed ? p.acc : p.bubbleIn, shape: BoxShape.circle),
                  child: Icon24(Ic.reply, size: 18, color: _armed ? p.onAcc : p.text2),
                ),
              ),
            ),
          ),
          Transform.translate(offset: Offset(_dx, 0), child: widget.child),
        ],
      ),
    );
  }
}

/// Пузырь-«галька»: углы 20, у последнего в серии — «угол голоса» 5 со стороны автора.
class _Bubble extends StatelessWidget {
  const _Bubble(this.m, {required this.group, required this.runStart, required this.runEnd, this.quoteFrom, this.reaction});

  final Msg m;
  final bool group, runStart, runEnd;
  final String? quoteFrom, reaction;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, out = m.out;
    final fg = out ? p.onAcc : p.text, meta = out ? p.onAcc.withValues(alpha: .62) : p.text2;
    final corner = Radius.circular(runEnd ? 5 : 20);
    final metaRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(m.time, style: TextStyle(fontSize: 12, color: meta)),
        if (out) ...[const SizedBox(width: 3), Icon24(m.read ? Ic.read : Ic.sent, size: 16, color: meta, stroke: 2)],
      ],
    );
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .74),
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 6),
      decoration: BoxDecoration(
        color: out ? p.acc : p.bubbleIn,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: out ? const Radius.circular(20) : corner,
          bottomRight: out ? corner : const Radius.circular(20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (group && !out && runStart)
            Text(
              m.author!,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
            ),
          if (m.reply != null)
            Padding(
              padding: const EdgeInsets.only(top: 3, bottom: 4),
              child: _Quote(quoteFrom!, m.reply!.text, color: out ? p.onAcc : p.acc, textColor: meta),
            ),
          // Время встаёт в конец последней строки: под него оставлено место в тексте.
          Stack(
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    ..._spans(m.text, p, out),
                    WidgetSpan(child: SizedBox(width: out ? 62 : 42, height: 12)),
                  ],
                ),
                style: TextStyle(fontSize: 15, height: 1.35, color: fg),
              ),
              Positioned(right: 0, bottom: 0, child: metaRow),
            ],
          ),
          // Реакция выскакивает под текстом.
          if (reaction != null)
            TweenAnimationBuilder<double>(
              key: ValueKey(reaction),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 420),
              curve: Motion.pop,
              builder: (_, s, child) => Transform.scale(scale: s, alignment: Alignment.centerLeft, child: child),
              child: Container(
                margin: const EdgeInsets.only(top: 5, bottom: 1),
                padding: const EdgeInsets.fromLTRB(7, 2, 9, 2),
                decoration: BoxDecoration(color: (out ? p.onAcc : p.text).withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                child: Text.rich(
                  TextSpan(children: [TextSpan(text: reaction, style: const TextStyle(fontSize: 15)), const TextSpan(text: ' 1')]),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: meta),
                ),
              ),
            ),
        ],
      ),
    );
    if (out) return Align(alignment: Alignment.centerRight, child: bubble);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (group) ...[SizedBox(width: 32, child: runEnd ? Avatar(m.author!.substring(0, 1), size: 32) : null), const SizedBox(width: 8)],
        Flexible(child: bubble),
      ],
    );
  }

  /// Упоминания подсвечены цветом акцента.
  static List<InlineSpan> _spans(String text, Palette p, bool out) {
    final spans = <InlineSpan>[];
    text.splitMapJoin(
      RegExp(r'@[\wа-яё]+', caseSensitive: false),
      onMatch: (m) {
        spans.add(
          TextSpan(
            text: m[0],
            style: TextStyle(color: out ? p.onAcc : p.acc, fontWeight: FontWeight.w500, backgroundColor: (out ? p.onAcc : p.acc).withValues(alpha: .14)),
          ),
        );
        return '';
      },
      onNonMatch: (s) {
        spans.add(TextSpan(text: s));
        return '';
      },
    );
    return spans;
  }
}
