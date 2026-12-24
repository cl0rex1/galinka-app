import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'appearance.dart';
import 'attach.dart';
import 'contacts.dart';
import 'emoji.dart';
import 'home.dart';
import 'hotbar.dart';
import 'empty.dart';
import 'icons.dart';
import 'live.dart';
import 'media.dart';
import 'prefs.dart';
import 'message_menu.dart';
import 'permission.dart';
import 'profile.dart';
import 'search.dart';
import 'theme.dart';
import 'voice.dart';
import 'wallpaper.dart';
import 'widgets.dart';

/// Судьба своего сообщения: ушло, уходит или не ушло.
enum Sent { done, sending, failed }

typedef Reaction = ({String emoji, int count, bool mine});

class Msg {
  const Msg(this.text, this.time,
      {this.author, this.read = false, this.reply, this.wave, this.seconds = 0, this.photos, this.file, this.audio, this.edited = false, this.forwardFrom,
      this.id, this.nonce, this.at, this.senderId, this.state = Sent.done, this.reactions = const [], this.remote, this.album});

  /// Вложение на сервере и альбом: снимки, отправленные вместе, — отдельные сообщения с одним [album].
  final RemoteFile? remote;
  final String? album;

  /// Номер на сервере, его же — у отправителя, и одноразовый номер отправки: по нему узнаётся своё сообщение,
  /// пока у него ещё нет [id]. У демо-сообщений ничего этого нет.
  final String? id, senderId, nonce;
  final DateTime? at;
  final Sent state;
  final List<Reaction> reactions;

  final String text, time;
  final bool edited;

  /// То же сообщение с новым текстом и пометкой «изм.».
  Msg withText(String t) => copyWith(text: t, edited: true);

  Msg copyWith({String? text, String? time, bool? edited, bool? read, Sent? state, String? id, String? nonce, DateTime? at, RemoteFile? remote}) => Msg(text ?? this.text, time ?? this.time,
      author: author, read: read ?? this.read, reply: reply, wave: wave, seconds: seconds, photos: photos, remote: remote ?? this.remote, album: album, file: file, audio: audio,
      edited: edited ?? this.edited, forwardFrom: forwardFrom,
      id: id ?? this.id, nonce: nonce ?? this.nonce, at: at ?? this.at, senderId: senderId, state: state ?? this.state, reactions: reactions);

  /// Пересланное: чьё оно было («Вы» — своё). В пузыре — «Переслано», ниже кружок и имя автора.
  final String? forwardFrom;

  /// null — своё сообщение.
  final String? author;
  final bool read;

  /// На что отвечает это сообщение.
  final Msg? reply;

  /// Голосовое: волна и длина.
  final List<double>? wave;
  final int seconds;

  /// Запись голосового: путь к файлу или blob-ссылка в вебе; у демо-голосовых её нет.
  final String? audio;

  /// Снимки (номер заглушки или байты настоящего фото) и файл.
  final List<Object>? photos;
  final FileInfo? file;

  bool get out => author == null;
  String get preview => text.isNotEmpty
      ? text
      : wave != null
      ? 'Голосовое, ${formatSeconds(seconds)}'
      : photos != null
      ? (photos!.length == 1 ? 'Фото' : '${photos!.length} фото')
      : file?.name ?? text;
}

const _demoWave = [
  .2, .35, .6, .45, .8, .95, .7, .5, .3, .55, .75, .9, .6, .4, .25, .45, .7, .85, //
  .65, .5, .35, .6, .8, .55, .3, .2, .4, .65, .9, .7, .45, .3, .5, .35, .2, .15,
];

// ponytail: демонстрационная переписка, пока клиент не подключён к серверу.
const _group = [
  Msg('@кирилл, захвати гитару!', '20:12', author: 'Маша'),
  Msg('Закат с балкона, пока ждём', '20:14', author: 'Маша'),
  Msg('', '20:14', author: 'Маша', photos: [11]),
  Msg('', '20:15', author: 'Маша', wave: _demoWave, seconds: 14),
  Msg('Уже в чехле, выезжаю через десять минут', '20:19', read: true),
  Msg('Шашлык с меня', '20:30', author: 'Денис'),
  Msg('Калину соберём заодно', '20:31', author: 'Денис'),
  Msg('Беру угли', '20:33', read: true),
  Msg('Мы уже во дворе', '20:38', author: 'Маша'),
  Msg('@кирилл, возьми ещё плед', '20:40', author: 'Денис'),
  Msg('И колонку', '20:41', author: 'Денис'),
];
const _private = [
  Msg('Привет! Как ты?', '18:02', author: 'они'),
  Msg('Привет, всё хорошо', '18:05', read: true),
  Msg('Увидимся в субботу?', '18:07', author: 'они'),
];

/// Переписки чатов из [demoChats]: последнее сообщение совпадает со строкой в списке (за этим следит тест).
const _demo = {
  'Избранное': [Msg('Купить зерновой кофе', '19:10')],
  'Пятница у Дениса': _group,
  'Маша Соколова': [..._private, Msg('', '20:36', author: 'они', photos: [4])],
  'Семья и дача': [
    Msg('В воскресенье всё в силе?', '17:40', author: 'Мама'),
    Msg('Да, я на машине, заберу всех', '17:48', author: 'Папа'),
    Msg('Что привезти?', '17:52', read: true),
    Msg('Только пирог, остальное есть', '17:58', author: 'Мама'),
    Msg('пирог будет к семи', '18:04', read: true),
  ],
  'Дизайн-кружок': [
    Msg('Собрала подборку шрифтов с кириллицей', '15:47', author: 'Вера'),
    Msg('Третий хорош, остальные тесноваты', '16:05', author: 'Илья'),
    Msg('В среду разберём на встрече', '16:10', author: 'Вера'),
    Msg('', '16:22', author: 'Илья', wave: _demoWave, seconds: 42),
  ],
  'Антон Ким': [
    Msg('Макеты посмотрел, всё понятно', '17:12', author: 'они'),
    Msg('Пришлёшь исходники?', '17:13', author: 'они'),
  ],
  'Неля': [
    Msg('Кто едет за тортом? Давай монетку', '18:40', author: 'они'),
    Msg('Я за решку', '18:41', read: true),
    Msg('Монетка: орёл', '18:42', author: 'они'),
  ],
};

/// Пересланное в чаты за этот запуск, по имени чата: появляется, когда чат откроют.
/// ponytail: живёт до перезапуска; с сервером пересылка станет обычной отправкой.
final forwarded = <String, List<Msg>>{};

/// ponytail: у остальных чатов (например, открытых из контактов) одна общая личная переписка.
List<Msg> demoMessages(ChatPreview c) => c.fresh || c.id != null ? const [] : _demo[c.name] ?? _private;

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key, required this.chat, this.focus});

  final ChatPreview chat;

  /// Найденное сообщение: после открытия лента едет к нему и подсвечивает.
  final Msg? focus;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  // Высота стеклянной шапки и нижней панели: столько ленте оставить сверху и снизу.
  double _topH = 0, _bottomH = 0;
  late final _msgs = [...demoMessages(widget.chat), ...?forwarded[widget.chat.name]];
  var _list = GlobalKey<AnimatedListState>();
  final _scroll = ScrollController();

  /// Чат на сервере; null — демо. Имя, «печатает…» и закреп берутся свежие: [_chat].
  late final _live = widget.chat.id == null ? null : Live.i;
  ChatPreview get _chat => _live?.byId(widget.chat.id) ?? widget.chat;
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _loading = false, _more = false, _older = false;

  /// Каким чат был при открытии: сколько непрочитанного и с какого места.
  late final _was = _chat;

  /// До какого времени уже сказали серверу «прочитано».
  late DateTime? _readTo = _was.readAt;

  /// Сообщение, с которого началось непрочитанное: над ним черта, с него открывается чат.
  String? _newId;

  /// Первая страница с сервера пришла; [_placing] — лента едет к непрочитанному, этого пути не видно.
  bool _opened = false, _placing = false;

  /// Лента прокручена вверх: видна кнопка «Вниз».
  bool _far = false;
  Timer? _reading;

  /// Непрочитанные упоминания, старые первыми: к ним ведёт кнопка «@».
  List<String> _mentions = [];

  /// День переписки из списка чатов; написанное в этом сеансе — всегда «Сегодня».
  late final _old = {...demoMessages(widget.chat)};
  String _day(Msg m) => m.at != null ? dayLabel(m.at!) : !_old.contains(m) ? 'Сегодня' : switch (widget.chat.time) { 'Вчера' => 'Вчера', 'Пн' => 'Понедельник', _ => 'Сегодня' };

  /// Черновик из списка чатов ждёт в поле ввода.
  late final _input = TextEditingController(text: _chat.draft.isNotEmpty ? _chat.draft : widget.chat.status == 'Черновик:' ? widget.chat.last : null);
  final _focus = FocusNode();
  Msg? _reply;

  /// Какое сообщение сейчас правится; его текст стоит в поле ввода.
  Msg? _editing;

  /// Строки ленты по сообщению — чтобы доехать до нужного.
  /// ponytail: доезжает только до построенных строк; при длинной истории с сервера понадобится подгрузка вокруг сообщения.
  final _rows = <Msg, GlobalKey>{};

  /// Сообщение, которое сейчас подсвечено после перехода.
  Msg? _flash;

  /// Доехать до сообщения и мигнуть фоном строки. Чужого сообщения в ленте нет — ничего не делает.
  Future<void> _jumpTo(Msg to) async {
    // Цитата и находка поиска — копии: само сообщение ищем в ленте по номеру.
    var m = to.id == null ? to : _msgs.where((x) => x.id == to.id).firstOrNull;
    if (m == null) {
      final got = await _ask(() => _live!.history(widget.chat.id!, through: to.id));
      if (got == null || !mounted) return;
      _reset(got.msgs, got.more);
      m = _msgs.where((x) => x.id == to.id).firstOrNull;
      if (m == null) return _toast('Этого сообщения уже нет', Ic.info);
    }
    m = _anchor(m);
    final row = await _reach(m);
    if (row == null || !row.mounted) return;
    Scrollable.ensureVisible(row, alignment: .4, duration: Motion.long, curve: Motion.screen);
    setState(() => _flash = m);
    Timer(const Duration(milliseconds: 1400), () => mounted && _flash == m ? setState(() => _flash = null) : null);
  }

  /// Лента строит только видимое: едем по экрану, пока строка не появится. Сначала вверх, а если [m] ниже — вниз.
  Future<BuildContext?> _reach(Msg m) async {
    final shown = _msgs.lastIndexWhere((x) => _rows[x]?.currentContext != null), up = shown < 0 || _msgs.indexOf(m) <= shown;
    for (var n = 0; n < 400 && _rows[m]?.currentContext == null; n++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) return null;
      final at = _scroll.position, end = up ? at.maxScrollExtent : 0.0;
      if (_rows[m]?.currentContext != null || at.pixels == end && n > 1) break;
      final step = at.viewportDimension * .8;
      at.jumpTo((at.pixels + (up ? step : -step)).clamp(0, at.maxScrollExtent));
    }
    return _rows[m]?.currentContext;
  }

  /// Открыть чат с непрочитанного: черта встаёт под шапку. Если всё новое помещается на экран, лента остаётся внизу.
  Future<void> _toNew() async {
    final m = _msgs.where((x) => x.id == _newId).firstOrNull;
    if (m == null) return;
    setState(() => _placing = true);
    final row = (await _reach(m))?.findRenderObject();
    if (!mounted) return;
    if (row != null && _scroll.hasClients) {
      final at = _scroll.position, top = RenderAbstractViewport.of(row).getOffsetToReveal(row, 1).offset;
      at.jumpTo((top + _topH + 48).clamp(0, at.maxScrollExtent));
    }
    setState(() => _placing = false);
  }

  /// К последним сообщениям; издалека — рывком, чтобы не ждать.
  void _toEnd() {
    final at = _scroll.position;
    if (at.pixels > at.viewportDimension * 2) at.jumpTo(at.viewportDimension);
    at.animateTo(0, duration: Motion.long, curve: Motion.screen);
  }

  /// К следующему упоминанию.
  void _toMention() {
    final id = _mentions.first;
    setState(() => _mentions = _mentions.sublist(1));
    _jumpTo(Msg('', '', id: id));
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 800) _loadOlder();
    final far = _scroll.position.pixels > 320;
    if (far != _far) setState(() => _far = far);
    _reading ??= Timer(const Duration(milliseconds: 250), () {
      _reading = null;
      if (mounted) _markRead();
    });
  }

  /// Поиск по этой переписке: найденное закрывает поиск, лента едет к сообщению.
  // Поиск открывают из профиля; кружки идут из правого верхнего угла, где был профиль.
  void _search() => Navigator.of(context).push(foamRoute(SearchScreen(
        chats: [widget.chat],
        messages: _msgs,
        onOpen: (_, {focus}) {
          Navigator.of(context).pop();
          if (focus != null) Future.delayed(const Duration(milliseconds: 360), () => mounted ? _jumpTo(focus) : null);
        },
      ), from: Offset(MediaQuery.sizeOf(context).width - 40, MediaQuery.paddingOf(context).top + 30)));

  // ——— Чат на сервере ———

  /// Запрос к серверу; отказ — уведомлением над полем ввода, тогда ответа нет.
  Future<T?> _ask<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on ApiError catch (e) {
      if (mounted) _toast(e.message, Ic.info);
      return null;
    }
  }

  /// Показать ленту заново: первая загрузка или разрыв, который по одному сообщению не залатать.
  void _reset(List<Msg> history, bool more) => setState(() {
        _msgs
          ..clear()
          ..addAll(history)
          ..addAll(_live!.outbox[widget.chat.id] ?? const []);
        _rows.clear();
        _picked.clear();
        _more = more;
        _list = GlobalKey();
      });

  /// Свежая страница истории: при открытии, после обрыва связи и когда сервер просит перечитать чат.
  Future<void> _load() async {
    if (_loading) {
      _stale = true;
      return;
    }
    _loading = true;
    try {
      final first = !_opened;
      // Непрочитанного больше страницы — берём всё с места, где остановились.
      final got = await _live!.history(widget.chat.id!, since: first && _was.unread > 40 ? _was.readAt : null);
      if (!mounted) return;
      _opened = true;
      final known = {for (final m in _msgs) ?m.id};
      if (known.isEmpty || got.more && !got.msgs.any((m) => known.contains(m.id))) {
        _reset(got.msgs, got.more);
      } else {
        final ids = {for (final m in got.msgs) m.id}, from = got.msgs.firstOrNull?.at;
        for (final m in [..._msgs]) {
          if (m.id != null && !ids.contains(m.id) && (from == null || !m.at!.isBefore(from))) _drop(m);
        }
        got.msgs.forEach(_take);
      }
      if (first && _was.unread > 0 && _was.readAt != null) {
        final start = _msgs.where((m) => m.id != null && !m.out && m.at!.isAfter(_was.readAt!)).firstOrNull;
        if (start != null) _newId = _anchor(start).id;
        if (widget.focus == null) await _toNew();
      }
      _markSoon();
    } on ApiError catch (e) {
      if (mounted && _msgs.isEmpty) _toast(e.message, Ic.info);
    } finally {
      _loading = false;
      if (mounted) setState(() {});
    }
    if (_stale && mounted) {
      _stale = false;
      await _load();
    }
    // До края могли долистать без связи: прокрутка оттуда уже не позовёт.
    WidgetsBinding.instance.addPostFrameCallback((_) => _nearTop());
  }

  /// Пока читали историю, сервер попросил перечитать её ещё раз.
  bool _stale = false;

  // ——— Альбомы ———

  final _albums = <String, List<Object>>{};

  List<Msg> _albumOf(Msg m) => m.album == null ? [m] : [for (final x in _msgs) if (x.album == m.album) x];

  /// Альбом показывает одна строка: та, где подпись, иначе последняя. С ней и работают меню, ответ и выбор.
  Msg _anchor(Msg m) {
    if (m.album == null) return m;
    final all = _albumOf(m);
    return all.where((x) => x.text.isNotEmpty).firstOrNull ?? all.lastOrNull ?? m;
  }

  /// Сообщение, каким его видно: у альбома — со всеми снимками.
  Msg _whole(Msg m) {
    if (m.album == null) return m;
    final all = _albumOf(m), photos = [for (final x in all) ...?x.photos], old = _albums[m.album];
    // Прежний список, если снимки те же: по нему просмотр находит миниатюру.
    final same = old != null && listEquals(old, photos) ? old : _albums[m.album!] = photos;
    return Msg(m.text, m.time, author: m.author, read: m.read, reply: all.map((x) => x.reply).nonNulls.firstOrNull, photos: same, edited: m.edited,
        forwardFrom: m.forwardFrom, id: m.id, nonce: m.nonce, at: m.at, senderId: m.senderId, state: m.state, reactions: m.reactions);
  }

  void _nearTop() => mounted && _live?.offline == false && _scroll.hasClients && _scroll.position.extentAfter < 800 ? _loadOlder() : null;

  /// Прокрутка к началу подгружает то, что раньше.
  Future<void> _loadOlder() async {
    final first = _msgs.where((m) => m.id != null).firstOrNull;
    if (_older || !_more || first == null) return;
    _older = true;
    try {
      final list = _list, got = await _live!.history(widget.chat.id!, before: first.id);
      if (!mounted || list != _list) return; // ленту успели показать заново
      final n = _msgs.length;
      _msgs.insertAll(0, got.msgs);
      _list.currentState!.insertAllItems(n, got.msgs.length, duration: Duration.zero);
      setState(() => _more = got.more);
    } on ApiError {
      // Прокрутка попробует ещё раз.
    } finally {
      _older = false;
    }
  }

  /// Сообщение с сервера: новое — в конец ленты, известное — на своё место. Своё узнаётся по nonce.
  void _take(Msg m) {
    final i = _msgs.indexWhere((x) => x.id == m.id || x.nonce != null && x.nonce == m.nonce && x.out == m.out);
    if (i >= 0) return _swap(_msgs[i], m);
    // Неотправленные остаются внизу.
    final at = _msgs.indexWhere((x) => x.id == null || x.at!.isAfter(m.at!)), n = at < 0 ? _msgs.length : at;
    _msgs.insert(n, m);
    // Снимки своего альбома встают на место одной строки: без вылета каждого.
    _list.currentState?.insertItem(_msgs.length - 1 - n, duration: m.album != null && m.out ? Duration.zero : Motion.long);
  }

  /// Новое состояние сообщения на прежней строке: с ним переходят выбор, ответ и правка.
  void _swap(Msg old, Msg m) {
    final i = _msgs.indexOf(old);
    if (i < 0) return;
    _msgs[i] = m;
    if (_rows.remove(old) case final row?) _rows[m] = row;
    if (_picked.remove(old)) _picked.add(m);
    if (_reply == old) _reply = m;
    if (_editing == old) _editing = m;
    if (_flash == old) _flash = m;
    if (_menuFor == old) _menuFor = m;
  }

  void _onEvent(Map<String, dynamic> e) {
    if (e['type'] == 'connected') {
      _load();
      if (_people.isEmpty) _meet(); // чат открыли без связи
      return;
    }
    if (e['chatId'] != widget.chat.id) return;
    Msg? mine() => _msgs.where((m) => m.out && m.nonce != null && m.nonce == e['nonce']).firstOrNull;
    switch (e['type']) {
      case 'message':
        setState(() => _take(_live!.message(e['message'] as Map<String, dynamic>)));
        _markSoon();
      case 'draft' when _editing == null && _input.text.trim() == _draft.trim():
        // Дописали на другом устройстве, а здесь поле не трогали.
        _input.text = _draft = e['draft'] as String? ?? '';
      case 'sending' || 'failed' || 'sent':
        final m = mine(), to = switch (e['type']) { 'sending' => Sent.sending, 'failed' => Sent.failed, _ => Sent.done };
        // Событие с самим сообщением могло прийти раньше ответа на отправку.
        if (m != null && m.id == null) setState(() => _swap(m, m.copyWith(state: to, id: e['id'] as String?)));
        if (to == Sent.failed) _toast(e['error'] as String, Ic.info);
      case 'dropped':
        if (mine() case final m?) _drop(m);
      case 'read' when e['userId'] != _live!.myId:
        final last = _msgs.lastIndexWhere((m) => m.id == e['lastMessageId']);
        setState(() {
          for (var i = 0; i <= last; i++) {
            if (_msgs[i].out && !_msgs[i].read && _msgs[i].id != null) _swap(_msgs[i], _msgs[i].copyWith(read: true));
          }
        });
      case 'refresh' when e['removedUserId'] == _live!.myId:
        _left();
      case 'refresh':
        final gone = e['deletedId'];
        if (gone == null) {
          _load();
        } else if (_msgs.where((m) => m.id == gone).firstOrNull case final m?) {
          _drop(m);
        }
    }
  }

  /// Группы больше нет или вас из неё убрали: закрыть чат со всем, что над ним открыто.
  void _left() {
    final route = ModalRoute.of(context), nav = Navigator.of(context);
    if (route == null || !route.isActive) return;
    nav.popUntil((r) => r == route);
    showToast(context, 'Вы больше не в группе «${_chat.name}»', icon: Ic.info, bottom: 96);
    nav.pop();
  }

  /// Новые строки появятся только в следующем кадре.
  void _markSoon() => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _markRead() : null);

  /// Самое новое сообщение из тех, что на экране.
  Msg? get _seen {
    final end = MediaQuery.sizeOf(context).height - _bottomH;
    for (final m in _msgs.reversed) {
      final row = m.id == null ? null : _rows[_anchor(m)]?.currentContext?.findRenderObject() as RenderBox?;
      if (row != null && row.attached && row.localToGlobal(Offset.zero).dy < end) return m;
    }
    return null;
  }

  /// Прочитано то, что на экране, — только пока приложение открыто.
  void _markRead() {
    final life = WidgetsBinding.instance.lifecycleState;
    if (_placing || life != null && life != AppLifecycleState.resumed) return;
    final last = _seen, before = _readTo;
    if (last == null || before != null && !last.at!.isAfter(before)) return;
    _readTo = last.at;
    final seen = {for (final m in _msgs) if (!m.at!.isAfter(last.at!)) m.id};
    setState(() => _mentions = [for (final id in _mentions) if (!seen.contains(id)) id]);
    _live!.read(widget.chat.id!, last.id!).catchError((_) => _readTo = before);
  }

  /// Сколько нового ниже экрана.
  int get _below => _readTo == null ? 0 : _msgs.where((m) => m.id != null && !m.out && m.at!.isAfter(_readTo!)).length;

  // ——— Черновик ———

  /// Что из поля уже сохранено.
  late String _draft = _chat.draft;
  Timer? _drafting;

  void _draftSoon() {
    _drafting?.cancel();
    _drafting = Timer(const Duration(seconds: 1), _keepDraft);
  }

  void _keepDraft() {
    _drafting?.cancel();
    final text = _input.text.trimRight();
    if (_editing != null || text == _draft) return;
    _draft = text;
    unawaited(_live!.saveDraft(widget.chat.id!, text));
  }

  // ——— Упоминание ———

  /// Начатое «@имя» перед курсором: где оно начинается и что уже набрано.
  ({int from, String q})? get _naming {
    final s = _input.selection;
    if (!widget.chat.group || !s.isValid || !s.isCollapsed) return null;
    final m = RegExp(r'(?:^|\s)@([\wа-яё]*)$', caseSensitive: false).firstMatch(_input.text.substring(0, s.start));
    return m == null ? null : (from: s.start - m[1]!.length, q: m[1]!.toLowerCase());
  }

  List<Contact> get _named {
    final n = _naming;
    if (n == null) return const [];
    return _people.values
        .where((c) => c.username != null && (c.username!.startsWith(n.q) || c.name.toLowerCase().split(' ').any((w) => w.startsWith(n.q))))
        .take(4)
        .toList();
  }

  void _mention(Contact c) {
    final n = _naming;
    if (n == null) return;
    final v = _input.value, name = '${c.username} ';
    _input.value = TextEditingValue(text: v.text.replaceRange(n.from, v.selection.start, name), selection: TextSelection.collapsed(offset: n.from + name.length));
  }

  DateTime _typed = DateTime(0);

  /// «печатает…» у собеседника держится 5 секунд — напоминаем раз в 3.
  void _tellTyping() {
    final now = DateTime.now();
    if (_input.text.trim().isEmpty || _editing != null || now.difference(_typed).inSeconds < 3) return;
    _typed = now;
    _live!.call('POST', '/chats/${widget.chat.id}/typing', body: {'action': 'typing'}).catchError((_) => null);
  }

  /// Нажатие на неотправленное: повторить или убрать.
  Future<void> _failedMenu(Msg m) async {
    final pick = await showGlassSheet<String>(context, handle: true, builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Сообщение не отправлено', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: context.pal.text)),
              const SizedBox(height: 14),
              Pill('Отправить ещё раз', primary: true, onTap: () => Navigator.of(sheet).pop('retry')),
              const SizedBox(height: 8),
              Pill('Удалить', onTap: () => Navigator.of(sheet).pop('drop')),
            ]),
          ),
        ));
    if (!mounted || pick == null) return;
    if (pick == 'retry') return _live!.retry(widget.chat.id!, m);
    _live!.drop(widget.chat.id!, m);
    final now = _msgs.where((x) => x.nonce == m.nonce).firstOrNull;
    if (now != null) _drop(now);
  }

  /// Поставить или снять свою реакцию; в Galinka она одна, поэтому прежняя снимается.
  Future<void> _react(Msg m, String e) async {
    if (_live == null) return setState(() => _reactions[m] == e ? _reactions.remove(m) : _reactions[m] = e);
    await _ask(() async {
      await _live.react(widget.chat.id!, m, e);
      return true;
    });
  }

  /// Закрепить или открепить: null — открепить.
  void _setPin(Msg? m) {
    if (_live == null) return setState(() => _pin = m?.preview);
    _ask(() => _live.call('PUT', '/chats/${widget.chat.id}/pin', body: {'messageId': m?.id}));
  }

  /// В группе закрепляет только владелец.
  bool get _canPin => _live == null || !widget.chat.group || _chat.owner;

  String? get _pinText => _live == null ? _pin : _chat.pin?.text;

  /// Выбранные сообщения. Пока выбрано хоть одно, касание отмечает сообщение, а внизу вместо поля — действия.
  final _picked = <Msg>{};
  bool get _picking => _picked.isNotEmpty;

  void _toggle(Msg m) {
    Haptic.selectionClick();
    setState(() => _picked.contains(m) ? _picked.remove(m) : _picked.add(m));
  }

  void _pick(Msg m) {
    FocusScope.of(context).unfocus();
    setState(() {
      _emoji = false;
      _picked.add(m);
    });
  }

  /// Выбранные в порядке ленты, сверху вниз.
  List<Msg> get _pickedInOrder => [for (final m in _msgs) if (_picked.contains(m)) m];

  void _deletePicked() => _delete(_pickedInOrder);

  /// Одно сообщение — его текст; несколько — «Кто: текст» по строке на сообщение.
  Future<void> _copyPicked() async {
    final ms = _pickedInOrder;
    final text = ms.length == 1 ? ms.single.text : ms.map((m) => '${_who(m)}: ${m.text.isNotEmpty ? m.text : m.preview}').join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(_picked.clear);
    _toast('Скопировано', Ic.copy);
  }

  /// Переслать: выбрать чат в шторке. В этот же чат копии встают в ленту, в другой — появятся, когда его откроют.
  Future<void> _forward(List<Msg> ms) async {
    final p = context.pal;
    final to = await showGlassSheet<ChatPreview>(context, handle: true, scroll: true, builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(ms.length == 1 ? 'Переслать' : 'Переслать: ${ms.length}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final c in _live?.chats ?? demoChats)
                      InkWell(
                        onTap: () => Navigator.of(sheet).pop(c),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          child: Row(children: [
                            Avatar(c.initials, photo: c.avatar, size: 40, icon: c.saved ? Ic.bookmark : null),
                            const SizedBox(width: 12),
                            Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.text))),
                          ]),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (to == null || !mounted) return;
    _sendTo(to, ms);
  }

  Future<void> _sendTo(ChatPreview to, List<Msg> ms) async {
    void done() => to.saved ? _toast('Сохранено в Избранное', Ic.bookmark) : _toast('Переслано в «${to.name}»', Ic.forward);
    if (_live != null) {
      setState(_picked.clear);
      final ok = await _ask(() async {
        final sent = await _live.forward(to, [for (final m in ms) for (final x in _albumOf(m)) if (x.id != null) x], loading: () => mounted ? _toast('Готовим файлы к пересылке…', Ic.forward) : null);
        if (mounted && to.id == widget.chat.id) sent.forEach(_post);
        return true;
      });
      if (ok != null && mounted && to.id != widget.chat.id) done();
      return;
    }
    final copies = [
      for (final m in ms)
        Msg(m.text, _now(), wave: m.wave, seconds: m.seconds, photos: m.photos, file: m.file, audio: m.audio, forwardFrom: m.forwardFrom ?? _who(m)),
    ];
    setState(_picked.clear);
    if (to.name == widget.chat.name) {
      copies.forEach(_post);
    } else {
      forwarded.putIfAbsent(to.name, () => []).addAll(copies);
      done();
    }
  }

  /// Пузырь, над которым открыто меню: в ленте он прячется, чтобы под размытием не было двойника.
  Msg? _menuFor;
  final _reactions = <Msg, String>{};
  bool _emoji = false;
  final _recent = <String>[];

  /// Вставить эмодзи на место курсора; оно же встаёт первым в «Недавние».
  void _insert(String e) {
    final v = _input.value, s = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    _input.value = TextEditingValue(text: v.text.replaceRange(s.start, s.end, e), selection: TextSelection.collapsed(offset: s.start + e.length));
    setState(() {
      _recent
        ..remove(e)
        ..insert(0, e);
      if (_recent.length > 24) _recent.removeLast();
    });
  }

  /// Стереть символ перед курсором целиком — эмодзи из нескольких кодов уходит за раз.
  void _backspace() {
    final v = _input.value, s = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final before = v.text.substring(0, s.start), cut = s.isCollapsed ? before.characters.skipLast(1).toString() : before;
    _input.value = TextEditingValue(text: cut + v.text.substring(s.end), selection: TextSelection.collapsed(offset: cut.length));
  }

  /// Высота клавиатуры: панель эмодзи встаёт ровно на её место. До первого показа клавиатуры — примерная.
  double _kb = 300;

  /// Панель ещё держит место, пока поднимается клавиатура, — поле не прыгает вниз и обратно.
  Timer? _handover;

  void _showKeyboard() {
    if (!_emoji) return;
    _handover?.cancel();
    _handover = Timer(const Duration(milliseconds: 450), () => mounted ? setState(() {}) : null);
    setState(() => _emoji = false);
  }

  void _toggleEmoji() {
    if (_emoji) return _showKeyboard();
    _handover?.cancel();
    setState(() => _emoji = true);
    // Поле остаётся в фокусе с курсором, но только для чтения — системная клавиатура уходит.
    // В вебе смена readOnly роняет движок при включённых спецвозможностях, там просто снимаем фокус.
    kIsWeb ? _focus.unfocus() : _focus.requestFocus();
  }

  // Запись голосового.
  bool _rec = false, _locked = false;
  int? _binned; // отменённая запись летит в корзину: сколько секунд в ней было
  Offset _drag = Offset.zero;
  final _wave = <double>[];
  final _clock = Stopwatch();
  final _recorder = VoiceRecorder();
  Future<bool>? _starting;
  Timer? _tick;
  late final AppLifecycleListener _life;

  /// Включить микрофон, если ещё не включён. Без доступа — свернуть запись и сказать почему.
  Future<bool> _mic() => _starting ??= _recorder.start().then((ok) {
        if (!ok && mounted) {
          _starting = null;
          if (_rec) {
            _tick?.cancel();
            _clock.stop();
            setState(() => _rec = false);
          }
          kIsWeb
              ? _toast('Разрешите микрофон в настройках браузера', Ic.mic)
              : showMicAccess(context);
        }
        return ok;
      });

  /// Палец ушёл раньше, чем началась запись: заранее включённый микрофон выключается.
  void _micOff() {
    if (_rec || _starting == null) return;
    final s = _starting!;
    _starting = null;
    s.then((ok) => ok ? _recorder.cancel() : null);
  }

  void _recStart() {
    if (_rec) return;
    Haptic.mediumImpact();
    _wave.clear();
    _clock
      ..reset()
      ..start();
    _mic();
    // Волна и пятно сами перерисовываются каждый кадр; экран обновляется только ради секунд.
    _tick = Timer.periodic(LiveWave.sample, (_) {
      final s = _clock.elapsed.inSeconds;
      _wave.add(_recorder.level);
      if (s != (_clock.elapsed - LiveWave.sample).inSeconds) setState(() {});
    });
    setState(() {
      _rec = true;
      _binned = null;
      _locked = false;
      _drag = Offset.zero;
    });
  }

  void _recMove(Offset o) {
    if (!_rec || _locked) return;
    setState(() => _drag = Offset(o.dx.clamp(-200, 0), o.dy.clamp(-200, 0)));
    if (o.dx < -MicButton.cancelAt) {
      Haptic.lightImpact();
      _recStop(send: false, bin: true);
    } else if (o.dy < -MicButton.lockAt) {
      Haptic.selectionClick();
      setState(() => _locked = true);
    }
  }

  /// [bin] — запись отменили жестом или кнопкой: показать, как она уходит в корзину.
  Future<void> _recStop({required bool send, bool bin = false}) async {
    if (!_rec) return;
    _tick?.cancel();
    _clock.stop();
    final ms = _clock.elapsedMilliseconds, wave = compressWave(_wave);
    setState(() {
      _rec = _locked = false;
      if (bin) _binned = ms ~/ 1000;
    });
    final started = _starting;
    _starting = null;
    if (!(await started ?? false)) return;
    if (!send || ms < 1000) {
      await _recorder.cancel();
      // Запись стартует почти сразу, так что быстрое касание — это просто касание.
      if (send && mounted) ms < 350 ? _toast('Удерживайте, чтобы записать', Ic.mic) : _toast('Слишком коротко', Ic.mic);
      return;
    }
    final audio = await _recorder.stop();
    if (audio == null || !mounted) return;
    final m = Msg('', _now(), wave: wave, seconds: (ms / 1000).round(), audio: _live == null || kIsWeb ? audio : null, reply: _reply);
    if (_live == null) return _post(m);
    try {
      final bytes = kIsWeb ? await http.readBytes(Uri.parse(audio)) : await File(audio).readAsBytes();
      if (!kIsWeb) unawaited(File(audio).delete().then<void>((_) {}, onError: (_) {})); // дальше запись живёт в памяти
      if (mounted) _post(_live.post(widget.chat.id!, m, [Outgoing.voice(bytes)]));
    } on Exception {
      if (mounted) _toast('Запись не прочиталась. Попробуйте ещё раз', Ic.info);
    }
  }

  Future<void> _attach() async {
    final a = await showAttach(context);
    if (a == null || !mounted) return;
    if (_live == null) return _post(Msg('', _now(), photos: a.photos, file: a.file, reply: _reply));
    // Набранный текст уходит подписью: у нескольких частей — под последней.
    final caption = _editing == null ? _input.text.trim() : '', chat = widget.chat.id!;
    if (a.source case final f?) {
      if ((await f.length() ?? 0) > Outgoing.limit) return mounted ? _toast('Файл больше 100 МБ не отправить', Ic.info) : null;
      final Uint8List bytes;
      try {
        bytes = await f.readAsBytes();
      } catch (_) {
        return mounted ? _toast('Файл не прочитался', Ic.info) : null;
      }
      if (!mounted) return;
      if (bytes.isEmpty) return _toast('Этот файл пустой', Ic.info);
      _post(_live.post(
        chat,
        Msg(caption, '', file: (name: f.name, size: formatSize(bytes.length)), reply: _reply),
        [Outgoing(f.name, 'application/octet-stream', bytes, asFile: true)],
      ));
    } else {
      final all = a.photos!.whereType<Uint8List>().toList();
      if (all.any((b) => b.length > Outgoing.limit)) return _toast('Фото больше 100 МБ не отправить', Ic.info);
      // Сервер принимает до 10 вложений за раз.
      for (var i = 0; i < all.length; i += 10) {
        final part = all.sublist(i, math.min(all.length, i + 10)), last = i + 10 >= all.length;
        _post(_live.post(chat, Msg(last ? caption : '', '', photos: part, reply: i == 0 ? _reply : null), [for (final b in part) Outgoing.photo(b)]));
      }
    }
    if (caption.isNotEmpty) _input.clear();
  }

  static String _now() {
    final now = TimeOfDay.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  void _post(Msg m) {
    _msgs.add(m);
    _list.currentState!.insertItem(0, duration: Motion.long);
    setState(() => _reply = null);
  }
  late String? _pin = widget.chat.name == 'Пятница у Дениса' ? 'сбор в 20:00 на Лесной, 14' : null;

  /// Долгое нажатие или правая кнопка мыши: меню над размытой лентой.
  Future<void> _menu(BuildContext bubbleContext, Msg m, Widget bubble) async {
    if (m.state == Sent.failed) return _failedMenu(m);
    if (m.state == Sent.sending) return; // у сервера его ещё нет: ни ответить, ни переслать
    Haptic.mediumImpact();
    final box = bubbleContext.findRenderObject()! as RenderBox;
    final route = messageMenuRoute(
      rect: box.localToGlobal(Offset.zero) & box.size,
      bubble: bubble,
      out: m.out,
      inset: widget.chat.group ? 40 : 0,
      pinned: _live == null ? _pin == m.preview : m.id != null && _chat.pin?.id == m.id,
      pin: _canPin,
      // В личном чате «прочитано» уже видно; подробности есть у группы, реакций и правок.
      details: m.id != null && !widget.chat.saved && (widget.chat.group && m.out || m.reactions.isNotEmpty || m.edited),
      info: [m.time, if (m.out) m.read ? 'прочитано' : _live == null ? 'доставлено' : 'отправлено', if (m.edited) 'изменено']
          .join(' · '),
      copy: m.text.isNotEmpty,
      edit: m.out && m.text.isNotEmpty,
      save: !widget.chat.saved,
      reaction: _live == null ? _reactions[m] : m.reactions.where((r) => r.mine).firstOrNull?.emoji,
    );
    setState(() => _menuFor = m);
    // Пузырь возвращается в ленту, когда копия долетела обратно, а не в начале закрытия.
    route.completed.then((_) => mounted ? setState(() => _menuFor = null) : null);
    final pick = await Navigator.of(context).push(route);
    if (pick == null || !mounted) return;
    // Пока меню было открыто, сообщение могли прочитать, изменить или удалить.
    if (m.id != null) {
      final now = _msgs.where((x) => x.id == m.id).firstOrNull;
      if (now == null) return _toast('Этого сообщения уже нет', Ic.info);
      m = now;
    }
    switch (pick) {
      case 'reply':
        _replyTo(m);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.text));
        if (mounted) _toast('Скопировано', Ic.copy);
      case 'details':
        await _details(m);
      case 'edit':
        if (_live != null) _keepDraft(); // вернётся в поле после правки
        _input.text = m.text;
        _input.selection = TextSelection.collapsed(offset: m.text.length);
        setState(() {
          _editing = m;
          _reply = null;
        });
        _focus.requestFocus();
      case 'more':
        final e = await _pickReaction();
        if (e != null && mounted) _react(m, e);
      case 'pin':
        _setPin((_live == null ? _pin == m.preview : _chat.pin?.id == m.id) ? null : m);
      case 'forward':
        _forward([m]);
      case 'save':
        _sendTo((_live?.chats ?? demoChats).firstWhere((c) => c.saved), [m]);
      case 'select':
        _pick(m);
      case 'delete':
        _delete([m]);
      default:
        _react(m, pick);
    }
  }

  Future<String?> _pickReaction() => showGlassSheet<String>(context, handle: true, builder: (sheet) => SafeArea(
          child: EmojiPanel(recent: _recent, onPick: (e) => Navigator.of(sheet).pop(e)),
        ),
      );

  /// Уведомление над полем ввода.
  void _toast(String text, String icon) => showToast(context, text, icon: icon, bottom: 76);

  /// Удалить у себя или у всех. У всех — своё, а владельцу группы — любое: так же решает сервер.
  Future<void> _delete(List<Msg> ms) async {
    final n = ms.length, live = _live, chat = widget.chat.id, all = [for (final m in ms) ..._albumOf(m)];
    final done = n == 1 ? 'Сообщение удалено' : 'Удалено сообщений: $n';
    if (live == null) {
      all.forEach(_drop);
      if (n > 1 || _picking) _toast(done, Ic.trash);
      return;
    }
    var scope = 'all' as String?;
    if (!widget.chat.saved) {
      final any = all.every((m) => m.out || widget.chat.group && _chat.owner);
      scope = await choose(context, n == 1 ? 'Удалить сообщение?' : 'Удалить ${plural(n, 'сообщение', 'сообщения', 'сообщений')}?',
          [if (any) ('all', 'Удалить у всех'), ('me', 'Удалить только у себя')], red: any ? 'all' : 'me');
    }
    if (scope == null || !mounted) return;
    final back = [for (final m in all) if (m.id != null && live.canRestore(m)) m], undo = back.length == all.length;
    all.forEach(_drop);
    final gone = _ask(() async {
      await Future.wait([
        for (final m in all)
          if (m.id != null) live.delete(chat!, m, everyone: scope == 'all'),
      ]);
      return true;
    }).then((ok) {
      if (ok == null && mounted) _load(); // не удалилось — сообщение возвращается
      return ok ?? false;
    });
    showToast(context, scope == 'me' ? 'Удалено только у вас' : done, icon: Ic.trash, bottom: 76, action: undo ? 'Вернуть' : null, onAction: () async {
      if (!await gone) return;
      // Вернувшееся сообщение приходит событием, как новое.
      await _ask(() => Future.wait([for (final m in back) live.undelete(chat!, m)]));
    });
  }

  /// Кто прочитал, кто что поставил и что было до правки.
  Future<void> _details(Msg m) async {
    final got = await _ask(() => _live!.details(widget.chat.id!, m));
    if (got == null || !mounted) return;
    final p = context.pal, small = TextStyle(fontSize: 13, color: p.text2);
    Widget caption(String s) => Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 4), child: Text(s, style: small.copyWith(fontWeight: FontWeight.w600)));
    Widget person(Contact c, Widget end) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
          child: Row(children: [
            Avatar(c.initials, photo: c.avatar, size: 36),
            const SizedBox(width: 12),
            Expanded(child: Text(c.id == _live!.myId ? 'Вы' : c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.text))),
            const SizedBox(width: 8),
            end,
          ]),
        );
    await showGlassSheet<void>(context, handle: true, scroll: true, builder: (sheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .6),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
              if (got.reactions.isNotEmpty) ...[
                caption('Реакции'),
                for (final (emoji, who) in got.reactions)
                  for (final c in who) person(c, Text(emoji, style: const TextStyle(fontSize: 20))),
              ],
              if (widget.chat.group && m.out) ...[
                caption(got.readers.isEmpty ? 'Пока никто не прочитал' : 'Прочитали'),
                for (final (c, at) in got.readers) person(c, Text(whenText(at), style: small)),
              ],
              if (got.edits.isNotEmpty) ...[
                caption('Было до правки'),
                for (final (text, at) in got.edits)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(text, style: TextStyle(fontSize: 15, height: 1.35, color: p.text)),
                      const SizedBox(height: 2),
                      Text('изменено ${whenText(at)}', style: small),
                    ]),
                  ),
              ],
              if (got.reactions.isEmpty && got.edits.isEmpty && !(widget.chat.group && m.out)) caption('Подробностей у этого сообщения нет'),
            ]),
          ),
        ));
  }

  void _drop(Msg m) {
    if (!_msgs.contains(m)) return;
    final i = _msgs.indexOf(m), fromNewest = _msgs.length - 1 - i, group = widget.chat.group;
    final shown = _anchor(m) == m ? _whole(m) : null;
    _msgs.removeAt(i);
    _reactions.remove(m);
    _picked.remove(m);
    if (_reply == m) _reply = null;
    if (_editing == m) _stopEditing();
    _list.currentState!.removeItem(
      fromNewest,
      (_, a) => shown == null ? const SizedBox() : SizeTransition(
        sizeFactor: CurvedAnimation(parent: a, curve: Motion.screen),
        child: FadeTransition(
          opacity: a,
          child: Padding(padding: const EdgeInsets.only(top: 3), child: _Bubble(shown, group: group, runStart: false, runEnd: true, quoteFrom: shown.reply == null ? null : _who(shown.reply!))),
        ),
      ),
      duration: Motion.long,
    );
    setState(() {});
  }

  String _who(Msg m) => m.out
      ? 'Вы'
      : widget.chat.group
      ? m.author!
      : widget.chat.name;

  void _stopEditing() {
    _editing = null;
    _live == null ? _input.clear() : _input.text = _draft;
  }

  /// Правка встаёт на место старого сообщения: реакции и закреп переходят к новому тексту.
  void _saveEdit(String text) {
    final old = _editing!, i = _msgs.indexOf(old);
    _stopEditing();
    if (i < 0 || text == old.text) return setState(() {});
    final m = old.withText(text);
    _msgs[i] = m;
    if (_old.remove(old)) _old.add(m);
    final r = _reactions.remove(old);
    if (r != null) _reactions[m] = r;
    if (_pin == old.preview) _pin = m.preview;
    setState(() {});
    if (_live != null) {
      _ask(() async {
        await _live.edit(widget.chat.id!, m, text);
        return true;
      }).then((ok) => ok == null && mounted ? setState(() => _swap(_msgs.firstWhere((x) => x.id == old.id, orElse: () => old), old)) : null);
    }
  }

  void _replyTo(Msg m) {
    if (_editing != null) _stopEditing();
    setState(() => _reply = m);
    _focus.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    if (_live != null) {
      _meet();
      _live.addListener(_redraw);
      _sub = _live.events.listen(_onEvent);
      _input.addListener(_tellTyping);
      _input.addListener(_draftSoon);
      _scroll.addListener(_onScroll);
      if (_was.mention) _live.mentions(widget.chat.id!).then((ids) => mounted ? setState(() => _mentions = ids) : null, onError: (_) {});
    }
    _life = AppLifecycleListener(
      onResume: () => _live == null ? null : _markRead(),
      onHide: () {
        if (_live != null) _keepDraft();
        _rec ? _recStop(send: _locked) : _micOff();
      },
    );
    _recorder.warm(); // чтобы запись по зажатию начиналась сразу
    // Ждём, пока экран доедет: подсветка видна уже на месте.
    final f = widget.focus;
    final opened = Future<void>.delayed(const Duration(milliseconds: 360));
    if (_live == null) {
      if (f != null) opened.then((_) => mounted ? _jumpTo(f) : null);
    } else {
      // Известное из базы видно сразу, вместе с неотправленным; сервер потом добавит новое.
      _msgs
        ..addAll(_live.saved(widget.chat.id!))
        ..addAll(_live.outbox[widget.chat.id] ?? const []);
      _more = _msgs.any((m) => m.id != null);
      // Лента встаёт на место после въезда экрана: так он не дёргается.
      _load().then((_) => opened).then((_) => mounted && f != null ? _jumpTo(f) : null);
    }
  }

  /// Имена и фото участников группы.
  void _meet() {
    _count = _chat.members;
    if (widget.chat.group) _live!.members(widget.chat.id!).then((all) => mounted ? setState(() => _people = {for (final c in all) c.id: c}) : null, onError: (_) {});
  }

  void _redraw() {
    if (_chat.members != _count) _meet();
    setState(() {});
  }

  int _count = 0;

  /// Участники группы по номеру: их фото у сообщений.
  Map<String?, Contact> _people = const {};

  @override
  void dispose() {
    _live?.removeListener(_redraw);
    _reading?.cancel();
    // Список чатов узнает о черновике после кадра: сейчас дерево перестраивать нельзя.
    if (_live != null && _editing == null && _input.text.trimRight() != _draft) {
      final live = _live, id = widget.chat.id!, text = _input.text.trimRight();
      WidgetsBinding.instance.addPostFrameCallback((_) => Live.i == live ? live.saveDraft(id, text) : null);
    }
    _drafting?.cancel();
    _sub?.cancel();
    _scroll.dispose();
    _life.dispose();
    _tick?.cancel();
    _handover?.cancel();
    _recorder.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (_editing != null) return _saveEdit(text);
    _post(_live?.send(widget.chat.id!, text, reply: _reply) ?? Msg(text, _now(), reply: _reply));
    _input.clear(); // поле очищается сразу: очередь не ждёт сети
    if (_live != null) _keepDraft();
    _focus.requestFocus();
    setState(() {});
  }

  Msg? _at(int fromNewest) => fromNewest >= 0 && fromNewest < _msgs.length ? _msgs[_msgs.length - 1 - fromNewest] : null;

  /// Профиль собеседника; «Поиск» в нём возвращает сюда и открывает поиск по чату.
  /// Аватар в шапке: от его центра идут пузырьки профиля.
  final _avatar = GlobalKey();

  Future<void> _profile() async {
    final box = _avatar.currentContext?.findRenderObject() as RenderBox?;
    final size = MediaQuery.sizeOf(context);
    final from = box == null ? Offset(size.width - 32, 60) : box.localToGlobal(box.size.center(Offset.zero));
    final pick = await Navigator.of(context).push<String>(foamRoute(ProfileScreen(chat: _chat, messages: _msgs), from: from));
    if (!mounted) return;
    if (pick == 'search') _search();
    if (pick == 'left') _left();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, c = _chat;
    final status = c.status != null && c.status!.contains('печатает')
        ? Text(
            c.status!,
            style: TextStyle(fontSize: 13, color: p.acc),
          )
        : Text(
            _live?.offline ?? false
                ? 'нет связи'
                : c.group
                ? participants(c.members)
                : c.online
                ? 'в сети'
                : c.person?.seen ?? 'был(а) недавно',
            style: TextStyle(fontSize: 13, color: !c.group && c.online && !(_live?.offline ?? false) ? p.acc : p.text2),
          );
    // «Назад» сначала прячет панель эмодзи или снимает выбор, и только потом закрывает чат.
    return PopScope(
      canPop: !_picking && !_emoji,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_emoji) {
          _focus.unfocus();
          return setState(() => _emoji = false);
        }
        setState(_picked.clear);
      },
      child: Scaffold(
      body: Stack(
          children: [
            // Лента: новые сообщения снизу
            Positioned.fill(
              child: Stack(
                children: [
                  const Positioned.fill(child: ChatBackdrop()),
                  if (_msgs.isEmpty && !_loading)
                    Center(
                      child: const EmptyState(Figure.chat, 'Здесь пока тихо', sub: 'Напишите первое сообщение'),
                    ),
                  Opacity(opacity: _placing ? 0 : 1, child: AnimatedList(
                key: _list,
                controller: _scroll,
                reverse: true,
                padding: EdgeInsets.fromLTRB(12, _topH + 8, 12, _bottomH + 12),
                initialItemCount: _msgs.length,
                itemBuilder: (context, i, animation) {
                  final m = _at(i)!, newer = _at(i - 1), older = _at(i + 1);
                  // Остальные снимки альбома уже показаны в его строке; день первого из них не теряется.
                  if (_anchor(m) != m) return older == null || _day(older) != _day(m) ? Center(heightFactor: 1, child: _DatePill(_day(m))) : const SizedBox();
                  final shown = _whole(m), by = _people[m.senderId];
                  final runEnd = newer == null || newer.author != m.author, runStart = older == null || older.author != m.author;
                  final core = Builder(
                      builder: (bubbleContext) {
                        final b = _Bubble(
                          shown,
                          by: by,
                          group: c.group,
                          runStart: runStart,
                          runEnd: runEnd,
                          quoteFrom: shown.reply == null ? null : _who(shown.reply!),
                          reaction: _live == null ? _reactions[m] : m.reactions.isEmpty ? null : m.reactions.map((r) => '${r.emoji} ${r.count}').join('  '),
                          counted: _live != null,
                          onQuote: shown.reply == null ? null : () => _jumpTo(shown.reply!),
                        );
                        // В выборе касание по строке отмечает сообщение, а сам пузырь не нажимается.
                        return GestureDetector(
                          onTap: m.state == Sent.failed ? () => _failedMenu(m) : null,
                          onLongPress: _picking ? null : () => _menu(bubbleContext, m, b),
                          onSecondaryTap: _picking ? null : () => _menu(bubbleContext, m, b),
                          child: AbsorbPointer(absorbing: _picking, child: Opacity(opacity: _menuFor == m ? 0 : 1, child: b)),
                        );
                      },
                  );
                  final bubble = _picking || m.state != Sent.done ? core : _SwipeReply(onReply: () => _replyTo(m), child: core);
                  final on = _picked.contains(m);
                  final item = Column(
                    children: [
                      if (older == null || _day(older) != _day(m)) _DatePill(_day(m)),
                      if (m.id != null && m.id == _newId) const _NewLine(),
                      Padding(
                        key: _rows.putIfAbsent(m, GlobalKey.new),
                        padding: EdgeInsets.only(top: runStart && older != null ? 12 : 3),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _picking && m.state == Sent.done ? () => _toggle(m) : null,
                          child: AnimatedContainer(
                            duration: Duration(milliseconds: _flash == m ? 160 : on ? 120 : 700),
                            decoration: BoxDecoration(
                              color: p.acc.withValues(alpha: _flash == m ? .22 : on ? .12 : 0),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Row(children: [
                              // Кружок выбора выезжает слева и сдвигает ленту.
                              AnimatedContainer(
                                duration: Motion.short,
                                curve: Motion.screen,
                                width: _picking ? 34 : 0,
                                child: UnconstrainedBox(
                                  alignment: Alignment.centerLeft,
                                  clipBehavior: Clip.hardEdge,
                                  child: SizedBox(width: 34, child: Center(child: _Check(on))),
                                ),
                              ),
                              Expanded(child: bubble),
                            ]),
                          ),
                        ),
                      ),
                    ],
                  );
                  // Новое сообщение вылетает из-под поля ввода: лента раздвигается, пузырь взлетает
                  // на своё место с лёгким перелётом и дорастает из угла, где у него хвостик.
                  final a = CurvedAnimation(parent: animation, curve: Motion.screen);
                  final fly = CurvedAnimation(parent: animation, curve: Motion.pop);
                  final mine = m.author == null;
                  return SizeTransition(
                    sizeFactor: a,
                    alignment: Alignment.topCenter,
                    child: FadeTransition(
                      opacity: CurvedAnimation(parent: animation, curve: const Interval(0, .35)),
                      child: AnimatedBuilder(
                        animation: fly,
                        builder: (_, child) => Transform.translate(
                          offset: Offset(mine ? 24 * (1 - fly.value) : 0, 64 * (1 - fly.value)),
                          child: Transform.scale(
                            scale: .8 + .2 * fly.value,
                            alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft,
                            child: child,
                          ),
                        ),
                        child: item,
                      ),
                    ),
                  );
                },
              )),
            ],
              ),
            ),
            // «Вниз» и «@» стоят над полем ввода справа.
            Positioned(
              right: 8,
              bottom: _bottomH + 8,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _JumpButton(Ic.at, 'К упоминанию', shown: !_picking && _mentions.isNotEmpty, count: _mentions.length, onTap: _toMention),
                _JumpButton(Ic.down, 'К последним сообщениям', shown: !_picking && _far, count: _far ? _below : 0, onTap: _toEnd),
              ]),
            ),
            // Шапка парит над лентой, как поле ввода внизу: у «Назад», имени и аватара своё стекло,
            // а лента уходит под них. В режиме выбора — сплошная полоса, как панель выбора снизу.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Measured(
                onHeight: (h) => h == _topH || !mounted ? null : setState(() => _topH = h),
                child: _picking
                    ? Glass(
                        rim: false,
                        child: Container(
                          height: 60 + MediaQuery.paddingOf(context).top,
                          padding: EdgeInsets.only(left: 4, right: 4, top: MediaQuery.paddingOf(context).top),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line, width: .5))),
                          child: Row(children: [
                            TapIcon(tooltip: 'Отменить выбор', onPressed: () => setState(_picked.clear), icon: Icon24(Ic.close, color: p.text)),
                            const SizedBox(width: 4),
                            Text('Выбрано: ${_picked.length}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
                          ]),
                        ),
                      )
                    : DecoratedBox(
                        // Лёгкая тень сверху: под шапкой текст ленты не спорит с именем.
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [p.bg.withValues(alpha: .7), p.bg.withValues(alpha: 0)],
                          ),
                        ),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 6, 8, 10),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            // Как в Telegram на iOS 26: «Назад» слева, имя по центру, аватар справа.
                            Row(children: [
                              BarShell(
                                radius: 24,
                                child: TapIcon(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Center(
                                  child: Semantics(
                                    button: true,
                                    label: 'Профиль',
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: _profile,
                                      child: Press(
                                        child: BarShell(
                                          radius: 24,
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(minHeight: 48, minWidth: 120),
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                                              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                                                Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25, color: p.text)),
                                                if (!c.saved) DefaultTextStyle.merge(style: const TextStyle(fontSize: 12, height: 1.25), child: status),
                                              ]),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Semantics(
                                button: true,
                                label: 'Профиль',
                                excludeSemantics: true,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _profile,
                                  child: Press(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: barShadow(p)),
                                      child: Hero(
                                        key: _avatar,
                                        tag: 'avatar-${c.name}',
                                        child: Material(type: MaterialType.transparency, child: Avatar(c.initials, photo: c.avatar, size: 48, icon: c.saved ? Ic.bookmark : null)),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ]),
                            AnimatedSize(
                              duration: Motion.medium,
                              curve: Motion.screen,
                              alignment: Alignment.topCenter,
                              child: _pinText == null
                                  ? const SizedBox(width: double.infinity)
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: BarShell(
                                        radius: 18,
                                        child: SizedBox(
                                          height: 48,
                                          child: Row(children: [
                                            const SizedBox(width: 14),
                                            Container(width: 2, height: 26, decoration: BoxDecoration(color: p.acc, borderRadius: BorderRadius.circular(1))),
                                            const SizedBox(width: 10),
                                            // Полоска ведёт к самому сообщению.
                                            Expanded(
                                              child: GestureDetector(
                                                behavior: HitTestBehavior.opaque,
                                                onTap: _chat.pin == null || _live == null ? null : () => _jumpTo(Msg('', '', id: _chat.pin!.id)),
                                                child: SizedBox(
                                                  height: 48,
                                                  child: Align(
                                                    alignment: Alignment.centerLeft,
                                                    child: Text.rich(
                                                      TextSpan(children: [
                                                        const TextSpan(text: 'Закреплено: ', style: TextStyle(fontWeight: FontWeight.w600)),
                                                        TextSpan(text: _pinText),
                                                      ]),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(fontSize: 14, color: p.text2),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            if (!_canPin) const SizedBox(width: 14) else TapIcon(tooltip: 'Открепить', onPressed: () => _setPin(null), icon: Icon24(Ic.close, size: 20, color: p.text2)),
                                          ]),
                                        ),
                                      ),
                                    ),
                            ),
                          ]),
                        ),
                      ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Measured(
                onHeight: (h) => h == _bottomH || !mounted ? null : setState(() => _bottomH = h),
                // Панель выбора — во всю ширину на стекле; обычная панель парит: у каждой части своя подложка.
                child: _BottomBack(
                  picking: _picking,
                  child: SafeArea(
                    top: false,
                    child: _picking ? _PickBar(
              canCopy: _picked.any((m) => m.text.isNotEmpty),
              onDelete: _deletePicked,
              onCopy: _copyPicked,
              onForward: () => _forward(_pickedInOrder),
            ) : Container(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                children: [
                  // Кого упомянуть: участники, подходящие под начатое «@имя».
                  AnimatedSize(
                    duration: Motion.short,
                    curve: Motion.screen,
                    alignment: Alignment.bottomCenter,
                    child: _live == null || _named.isEmpty
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                            child: BarShell(
                              radius: 18,
                              child: Material(
                                type: MaterialType.transparency,
                                child: Column(children: [
                                  for (final c in _named)
                                    InkWell(
                                      onTap: () => _mention(c),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                        child: Row(children: [
                                          Avatar(c.initials, photo: c.avatar, size: 32),
                                          const SizedBox(width: 10),
                                          Flexible(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.text))),
                                          const SizedBox(width: 8),
                                          Text('@${c.username}', style: TextStyle(fontSize: 13, color: p.text2)),
                                        ]),
                                      ),
                                    ),
                                ]),
                              ),
                            ),
                          ),
                  ),
                  // Ответ: цитата над полем, крестик отменяет.
                  AnimatedSize(
                    duration: Motion.short,
                    curve: Motion.screen,
                    alignment: Alignment.bottomCenter,
                    child: _reply == null && _editing == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                            child: BarShell(
                            radius: 18,
                            child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Row(
                              children: [
                                Icon24(_editing != null ? Ic.pen : Ic.reply, size: 20, color: p.acc),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _editing != null
                                      ? _Quote('Изменение', _editing!.text, color: p.acc, textColor: p.text2)
                                      : _Quote(_who(_reply!), _reply!.preview, color: p.acc, textColor: p.text2),
                                ),
                                TapIcon(
                                  tooltip: _editing != null ? 'Не изменять' : 'Не отвечать',
                                  onPressed: () => setState(() => _editing != null ? _stopEditing() : _reply = null),
                                  icon: Icon24(Ic.close, size: 20, color: p.text2),
                                ),
                              ],
                            ),
                          ),
                          ),
                          ),
                  ),
                  Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // Состав ряда не меняется во время записи — иначе кнопка микрофона потеряет палец.
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: _rec || _binned != null
                            ? null
                            : BarShell(radius: 24, child: TapIcon(
                                tooltip: 'Вложение',
                                onPressed: _attach,
                                icon: Icon24(Ic.clip, color: p.text2),
                              ),
                              ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _rec
                            ? BarShell(
                                radius: 24,
                                child: RecordBar(
                                  seconds: _clock.elapsed.inSeconds,
                                  wave: _wave,
                                  locked: _locked,
                                  dragX: _drag.dx,
                                  onCancel: () => _recStop(send: false, bin: true),
                                ),
                              )
                            : _binned != null
                                // Подложка отдельно: стекло обрезает по своим краям, а микрофон взлетает над полем.
                                ? Stack(clipBehavior: Clip.none, children: [
                                    const Positioned.fill(child: BarShell(radius: 24, child: SizedBox.expand())),
                                    BinDrop(seconds: _binned!, onDone: () => setState(() => _binned = null)),
                                  ])
                                : MorphHero.chat(
                          tag: MorphHero.field,
                          ghost: Padding(
                            padding: const EdgeInsets.only(left: 16, right: 4),
                            child: Row(children: [
                              Expanded(
                                child: Text(
                                  _input.text.isEmpty ? 'Сообщение' : _input.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 15, color: _input.text.isEmpty ? p.text2 : p.text),
                                ),
                              ),
                              SizedBox(width: 48, child: Center(child: Icon24(Ic.smile, color: p.text2))),
                            ]),
                          ),
                          child: BarShell(
                          radius: 24,
                          // Поле ловит касание всей капсулой, а не только строкой текста в 23 px.
                          child: GestureDetector(
                          onTap: _focus.requestFocus,
                          child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.only(left: 16, right: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _input,
                                  focusNode: _focus,
                                  readOnly: _emoji && !kIsWeb,
                                  showCursor: true,
                                  minLines: 1,
                                  maxLines: 5,
                                  textInputAction: Prefs.i.enterSends ? TextInputAction.send : TextInputAction.newline,
                                  onSubmitted: Prefs.i.enterSends ? (_) => _send() : null,
                                  onTap: _showKeyboard,
                                  style: TextStyle(fontSize: 15, color: p.text),
                                  cursorColor: p.text,
                                  decoration: InputDecoration.collapsed(
                                    hintText: 'Сообщение',
                                    hintStyle: TextStyle(color: p.text2),
                                  ),
                                ),
                              ),
                              TapIcon(
                                tooltip: _emoji ? 'Клавиатура' : 'Эмодзи',
                                onPressed: _toggleEmoji,
                                icon: AnimatedSwitcher(
                                  duration: Motion.fast,
                                  transitionBuilder: (c, a) => RotationTransition(turns: Tween(begin: .75, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                                  child: Icon24(_emoji ? Ic.keyboard : Ic.smile, key: ValueKey(_emoji), color: _emoji ? p.acc : p.text2),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ),
                        ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      MorphHero.chat(
                        tag: MorphHero.action,
                        ghost: Center(child: Icon24(_input.text.trim().isNotEmpty ? Ic.send : Ic.mic, color: p.onAcc)),
                        child: MicButton(
                        hasText: _input.text.trim().isNotEmpty,
                        recording: _rec,
                        locked: _locked,
                        drag: _drag,
                        level: () => _wave.isEmpty ? 0 : _wave.last,
                        onSend: () => _rec ? _recStop(send: true) : _send(),
                        onTapMic: () => _toast('Удерживайте, чтобы записать', Ic.mic),
                        onDown: () => _mic(),
                        onUp: () => _rec && !_locked ? _recStop(send: false) : _micOff(),
                        onStart: _recStart,
                        onMove: _recMove,
                        onEnd: () {
                          if (!_locked) _recStop(send: true);
                        },
                      ),
                      ),
                    ],
                  ),
                  ),
                  // Эмодзи встают на место клавиатуры: пока одна уезжает, другая занимает её высоту.
                  Builder(builder: (_) {
                    final mq = MediaQuery.of(context), inset = mq.viewInsets.bottom;
                    if (inset > _kb) _kb = inset;
                    final keep = _emoji || (_handover?.isActive ?? false);
                    final area = keep && !_rec ? math.max(0.0, _kb - inset - mq.padding.bottom) : 0.0;
                    final h = _kb - mq.viewPadding.bottom;
                    return AnimatedSize(
                      // Клавиатура сама задаёт ход; без неё панель выезжает анимацией.
                      duration: inset > 0 || keep && !_emoji ? Duration.zero : Motion.medium,
                      curve: Motion.screen,
                      child: SizedBox(
                        width: double.infinity,
                        height: area,
                        child: area == 0
                            ? null
                            // Под эмодзи плотный фон: панель стоит на месте клавиатуры, переписка под ней не видна.
                            : ColoredBox(color: p.bg, child: ClipRect(
                                child: OverflowBox(
                                  alignment: Alignment.topCenter,
                                  minHeight: h,
                                  maxHeight: h,
                                  child: EmojiPanel(recent: _recent, onPick: _insert, onBackspace: _backspace),
                                ),
                              )),
                      ),
                    );
                  }),
                ],
              ),
            ),
                  ),
                ),
              ),
            ),
          ],
      ),
    ),
    );
  }
}

/// Фон нижней панели: стекло во всю ширину только в режиме выбора, иначе части панели парят сами.
class _BottomBack extends StatelessWidget {
  const _BottomBack({required this.picking, required this.child});
  final bool picking;
  final Widget child;

  @override
  Widget build(BuildContext context) => picking ? Glass(rim: false, child: child) : child;
}

/// Кружок выбора у сообщения: пустой или залитый с галочкой.
class _Check extends StatelessWidget {
  const _Check(this.on);
  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedContainer(
      duration: Motion.fast,
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? p.acc : Colors.transparent,
        border: Border.all(color: on ? p.acc : p.text2, width: 1.5),
      ),
      child: on ? Icon24(Ic.sent, size: 15, color: p.onAcc, stroke: 2.4) : null,
    );
  }
}

/// Нижняя панель выбора вместо поля ввода.
class _PickBar extends StatelessWidget {
  const _PickBar({required this.canCopy, required this.onDelete, required this.onCopy, required this.onForward});

  final bool canCopy;
  final VoidCallback onDelete, onCopy, onForward;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget act(String icon, String label, VoidCallback? onTap) => Expanded(
          child: Opacity(
            opacity: onTap == null ? .35 : 1,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon24(icon, size: 22, color: p.text),
                  const SizedBox(height: 3),
                  Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.text)),
                ]),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line, width: .5))),
      child: Row(children: [
        act(Ic.trash, 'Удалить', onDelete),
        act(Ic.copy, 'Копировать', canCopy ? onCopy : null),
        act(Ic.forward, 'Переслать', onForward),
      ]),
    );
  }
}

/// Черта, с которой начинается непрочитанное.
class _NewLine extends StatelessWidget {
  const _NewLine();

  @override
  Widget build(BuildContext context) {
    final p = context.pal, line = Expanded(child: Container(height: 1, color: p.acc.withValues(alpha: .35)));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('Новые сообщения', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.acc)),
        ),
        line,
      ]),
    );
  }
}

/// Круглая кнопка над полем ввода: вниз ленты или к упоминанию. Число — сколько там непрочитанного.
class _JumpButton extends StatelessWidget {
  const _JumpButton(this.icon, this.label, {required this.shown, required this.count, required this.onTap});

  final String icon, label;
  final bool shown;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedSwitcher(
      duration: Motion.short,
      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
      child: !shown
          ? const SizedBox(width: 48)
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                BarShell(radius: 24, child: TapIcon(tooltip: label, onPressed: onTap, icon: Icon24(icon, color: p.text))),
                if (count > 0)
                  Positioned(
                    top: -8,
                    child: IgnorePointer(
                      child: Container(
                        height: 18,
                        constraints: const BoxConstraints(minWidth: 18),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.acc, borderRadius: BorderRadius.circular(10)),
                        child: Text('$count', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.onAcc)),
                      ),
                    ),
                  ),
              ]),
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
  static const _threshold = 56.0, _limit = 80.0, _deadZone = 20.0;
  double _dx = 0, _from = 0, _pull = 0;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(() => setState(() => _dx = _from * (1 - Motion.screen.transform(_back.value))));

  bool get _armed => _dx <= -_threshold;

  void _update(DragUpdateDetails d) {
    // Случайное касание при прокрутке не двигает пузырь: сначала палец должен уйти влево на 20 пикселей.
    _pull += d.primaryDelta!;
    if (_dx == 0 && _pull > -_deadZone) return;
    final was = _armed;
    setState(() => _dx = (_dx + d.primaryDelta! * (_armed ? .35 : 1)).clamp(-_limit, 0));
    if (_armed != was) Haptic.selectionClick();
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
      onHorizontalDragStart: (_) {
        _back.stop();
        _pull = 0;
      },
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
  const _Bubble(this.m, {this.by, required this.group, required this.runStart, required this.runEnd, this.quoteFrom, this.reaction, this.counted = false, this.onQuote});

  /// Автор в группе, если участники уже пришли с сервера.
  final Contact? by;

  /// [reaction] уже с числом голосов; у демо она всегда одна.
  final bool counted;

  /// Нажатие на цитату — к исходному сообщению.
  final VoidCallback? onQuote;

  final Msg m;
  final bool group, runStart, runEnd;

  String get _mark => switch (m.state) { Sent.failed => Ic.info, Sent.sending => Ic.clock, _ => m.read ? Ic.read : Ic.sent };
  final String? quoteFrom, reaction;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, out = m.out;
    final fg = out ? p.onAcc : p.text, meta = out ? p.onAcc.withValues(alpha: .62) : p.text2;
    // Углы и размер текста — из «Оформления».
    final r = Prefs.i.bubbleRadius, round = Radius.circular(r), corner = Radius.circular(runEnd ? math.min(5, r) : r);
    final metaRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m.edited) Text('изм. ', style: TextStyle(fontSize: 12, color: meta)),
        Text(m.time, style: TextStyle(fontSize: 12, color: meta)),
        if (out) ...[const SizedBox(width: 3), Icon24(_mark, size: 16, color: meta, stroke: 2)],
      ],
    );
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .74),
      padding: m.photos != null ? const EdgeInsets.all(3) : const EdgeInsets.fromLTRB(12, 7, 12, 6),
      decoration: BoxDecoration(
        color: out ? p.acc : p.bubbleIn,
        borderRadius: BorderRadius.only(
          topLeft: round,
          topRight: round,
          bottomLeft: out ? round : corner,
          bottomRight: out ? corner : round,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (group && !out && runStart)
            Padding(
              padding: m.photos != null ? const EdgeInsets.fromLTRB(9, 4, 9, 4) : EdgeInsets.zero,
              child: Text(
                m.author!,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
              ),
            ),
          if (m.forwardFrom != null)
            Padding(
              padding: m.photos != null ? const EdgeInsets.fromLTRB(9, 4, 9, 4) : const EdgeInsets.only(bottom: 2),
              // Как в Telegram: «Переслано», ниже кружок с буквами автора и его имя.
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon24(Ic.forward, size: 13, color: meta, stroke: 2),
                  const SizedBox(width: 4),
                  Text('Переслано', style: TextStyle(fontSize: 12, color: meta)),
                ]),
                const SizedBox(height: 3),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: (out ? p.onAcc : p.text).withValues(alpha: .14)),
                    child: Text(
                      m.forwardFrom!.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0]).join().toUpperCase(),
                      style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: fg),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(m.forwardFrom!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: fg)),
                  ),
                ]),
              ]),
            ),
          if (m.reply != null)
            Padding(
              padding: const EdgeInsets.only(top: 3, bottom: 4),
              child: GestureDetector(
                onTap: onQuote,
                child: _Quote(quoteFrom!, m.reply!.preview, color: out ? p.onAcc : p.acc, textColor: meta),
              ),
            ),
          // Время встаёт в конец последней строки: под него оставлено место в тексте.
          if (m.photos != null)
            Stack(
              children: [
                ClipRRect(borderRadius: BorderRadius.circular(math.max(0, r - 3)), child: PhotoGrid(m.photos!)),
                if (m.state == Sent.sending)
                  Positioned.fill(child: Center(child: SendRing(m.nonce, size: 52, color: Colors.white, back: Colors.black.withValues(alpha: .5)))),
                // Время на снимке — на тёмной подложке; с подписью оно уходит под неё.
                if (m.text.isEmpty) Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .45), borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(m.time, style: const TextStyle(fontSize: 12, color: Colors.white)),
                        if (out) ...[const SizedBox(width: 3), Icon24(_mark, size: 16, color: Colors.white, stroke: 2)],
                      ],
                    ),
                  ),
                ),
              ],
            )
          else if (m.file != null)
            Stack(
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 2, bottom: m.text.isEmpty ? 16 : 6),
                  child: FileBody(m.file!, out: out, remote: m.remote, sending: m.state == Sent.sending ? m.nonce : null),
                ),
                if (m.text.isEmpty) Positioned(right: 0, bottom: 0, child: metaRow),
              ],
            )
          else if (m.wave != null)
            Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 4, right: 52),
                  child: VoiceBody(wave: m.wave!, seconds: m.seconds, audio: m.audio, remote: m.remote?.id, out: out),
                ),
                if (m.text.isEmpty) Positioned(right: 0, bottom: 0, child: metaRow),
              ],
            ),
          // Текст сообщения или подпись к вложению.
          if (m.text.isNotEmpty || m.photos == null && m.file == null && m.wave == null)
          Padding(
            padding: m.photos != null ? const EdgeInsets.fromLTRB(9, 6, 9, 3) : EdgeInsets.zero,
            child: Stack(
            children: [
              _BodyText(m.text, color: fg, accent: out ? p.onAcc : p.acc, tail: (out ? 62 : 42) + (m.edited ? 28 : 0)),
              Positioned(right: 0, bottom: 0, child: metaRow),
            ],
          ),
          ),
          // Реакция выскакивает под текстом.
          if (reaction != null)
            TweenAnimationBuilder<double>(
              key: ValueKey(reaction),
              tween: Tween(begin: 0, end: 1),
              duration: Motion.long,
              curve: Motion.pop,
              builder: (_, s, child) => Transform.scale(scale: s, alignment: Alignment.centerLeft, child: child),
              child: Container(
                margin: EdgeInsets.fromLTRB(m.photos != null ? 6 : 0, 5, 0, m.photos != null ? 5 : 1),
                padding: const EdgeInsets.fromLTRB(7, 2, 9, 2),
                decoration: BoxDecoration(color: (out ? p.onAcc : p.text).withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                child: Text.rich(
                  TextSpan(children: [TextSpan(text: reaction, style: const TextStyle(fontSize: 15)), if (!counted) const TextSpan(text: ' 1')]),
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
        // Аватарка автора в группе открывает его профиль; палец ловится на 40 × 48 вместе с полем над ней.
        if (group)
          runEnd
              ? Semantics(
                  button: true,
                  label: 'Профиль: ${m.author}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      final a = m.author!;
                      final who = m.senderId != null
                          ? by ?? Contact(a, id: m.senderId)
                          : demoContacts.firstWhere((c) => c.name == a || c.name.startsWith('$a '), orElse: () => Contact(a));
                      Navigator.of(context).push(slideRoute(ProfileScreen(chat: who.chat, messages: const [], inside: false)));
                    },
                    child: Padding(padding: const EdgeInsets.only(top: 16, right: 8), child: Avatar(m.author!.characters.first, photo: by?.avatar, size: 32)),
                  ),
                )
              : const SizedBox(width: 40),
        Flexible(child: bubble),
      ],
    );
  }
}

/// Куски текста сообщения: обычный, `@упоминание` или ссылка с её адресом.
List<({String text, Uri? link, bool mention})> textParts(String text) {
  final out = <({String text, Uri? link, bool mention})>[];
  void plain(String s) => s.isEmpty ? null : out.add((text: s, link: null, mention: false));
  text.splitMapJoin(
    RegExp(r'https?://[^\s<>"«»]+|@[\wа-яё]+', caseSensitive: false),
    onMatch: (m) {
      var s = m[0]!;
      if (s.startsWith('@')) {
        out.add((text: s, link: null, mention: true));
        return '';
      }
      // Точка и скобка в конце предложения — не часть адреса; скобка, открытая внутри адреса, — часть.
      var end = s.length;
      bool loose(String url) => url.endsWith(')') && ')'.allMatches(url).length > '('.allMatches(url).length;
      while (end > 0 && (".,;:!?']".contains(s[end - 1]) || loose(s.substring(0, end)))) {
        end--;
      }
      final tail = s.substring(end);
      s = s.substring(0, end);
      final link = Uri.tryParse(s);
      link == null || link.host.isEmpty ? plain(s) : out.add((text: s, link: link, mention: false));
      plain(tail);
      return '';
    },
    onNonMatch: (s) {
      plain(s);
      return '';
    },
  );
  return out;
}

/// Открыть ссылку из сообщения. Приглашение в группу своей Galinka открывается прямо здесь.
Future<void> openLink(BuildContext context, Uri link) async {
  final token = inviteToken('$link'), live = Live.i;
  final own = kIsWeb && Api.server.isEmpty ? Uri.base.host : Uri.parse(Api.server).host;
  if (token != null && live != null && link.host == own) return joinGroup(context, token);
  final ok = await launchUrl(link, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) showToast(context, 'Ссылка не открылась', icon: Ic.info);
}

/// Спросить и вступить в группу по приглашению.
Future<void> joinGroup(BuildContext context, String token) async {
  final yes = await choose(context, 'Вас приглашают в группу', const [(true, 'Вступить'), (false, 'Не сейчас')]);
  if (yes != true || !context.mounted) return;
  try {
    final chat = await Live.i!.join(token);
    if (context.mounted) await openChat(context, chat);
  } on ApiError catch (e) {
    if (context.mounted) showToast(context, e.message, icon: Ic.info);
  }
}

/// Текст сообщения: ссылки нажимаются, упоминания подсвечены. В конце остаётся место [tail] под время.
class _BodyText extends StatefulWidget {
  const _BodyText(this.text, {required this.color, required this.accent, required this.tail});

  final String text;
  final Color color, accent;
  final double tail;

  @override
  State<_BodyText> createState() => _BodyTextState();
}

class _BodyTextState extends State<_BodyText> {
  late var _parts = textParts(widget.text);
  final _taps = <Uri, TapGestureRecognizer>{};

  TapGestureRecognizer _tap(Uri link) => _taps[link] ??= TapGestureRecognizer()..onTap = () => openLink(context, link);

  @override
  void didUpdateWidget(_BodyText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _parts = textParts(widget.text);
  }

  @override
  void dispose() {
    for (final t in _taps.values) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          for (final part in _parts)
            TextSpan(
              text: part.text,
              recognizer: part.link == null ? null : _tap(part.link!),
              mouseCursor: part.link == null ? null : SystemMouseCursors.click,
              style: part.mention
                  ? TextStyle(color: widget.accent, fontWeight: FontWeight.w500, backgroundColor: widget.accent.withValues(alpha: .14))
                  : part.link == null
                      ? null
                      : TextStyle(color: widget.accent, decoration: TextDecoration.underline, decorationColor: widget.accent.withValues(alpha: .45)),
            ),
          WidgetSpan(child: SizedBox(width: widget.tail, height: 12)),
        ]),
        style: TextStyle(fontSize: Prefs.i.textSize, height: 1.35, color: widget.color),
      );
}
