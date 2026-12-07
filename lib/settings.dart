import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'appearance.dart';
import 'crash.dart';
import 'guide.dart';
import 'home.dart';
import 'icons.dart';
import 'intro.dart';
import 'prefs.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Версия и номер сборки приходят из сборки альфы (`--dart-define`), в локальном запуске — «dev».
const _version = String.fromEnvironment('VERSION', defaultValue: 'dev');
const _build = String.fromEnvironment('BUILD');

/// Варианты «кто может»: общие для разделов конфиденциальности.
const _who = {'all': 'Все', 'contacts': 'Мои контакты', 'nobody': 'Никто'};
const _autoload = {'all': 'Всегда', 'wifi': 'Только по Wi-Fi', 'never': 'Никогда'};

/// Настройки: карточка профиля, разделы списком, «Выйти». Каждый раздел — свой экран.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final a = context.appearance, s = Prefs.i;
    void go(Widget page) => Navigator.of(context).push(slideRoute(page));
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => _Page(
        title: 'Настройки',
        children: [
          const _ProfileCard(),
          _Card([
            _Nav(Ic.palette, 'Оформление', value: const ['Тёмная', 'Светлая', 'Как в системе'][a.theme.index], onTap: () => go(const _AppearancePage())),
            _Nav(Ic.chats, 'Чаты', onTap: () => go(const _ChatsPage())),
            _Nav(Ic.data, 'Данные и память', onTap: () => go(const _DataPage())),
          ]),
          _Card([
            _Nav(Ic.bell, 'Уведомления', value: s.get<bool>('n_private') || s.get<bool>('n_groups') ? 'Вкл.' : 'Выкл.', onTap: () => go(const _NotificationsPage())),
            _Nav(Ic.shield, 'Конфиденциальность', onTap: () => go(const _PrivacyPage())),
            _Nav(Ic.phone, 'Устройства', value: '1', onTap: () => go(const _DevicesPage())),
          ]),
          _Card([
            _Nav(Ic.info, 'О приложении', value: _version, onTap: () => go(const _AboutPage())),
          ]),
          _Card([
            _Nav(Ic.logout, 'Выйти', red: true, onTap: () => _confirm(
                  context,
                  title: 'Выйти из Galinka?',
                  text: 'Настройки останутся на телефоне. Войти можно будет снова с того же экрана.',
                  action: 'Выйти',
                  onYes: () => _leave(context),
                )),
          ]),
        ],
      ),
    );
  }
}

/// Выход: следующий запуск начнётся со вступления. Сейчас тоже возвращает к нему.
void _leave(BuildContext context) {
  Session.leave();
  Navigator.of(context).pushAndRemoveUntil(
    riseRoute(IntroScreen(firstLaunch: false, ready: Future.value(), onSeen: () {})),
    (_) => false,
  );
}

/// Свой аватар — круг цвета акцента с буквами имени: виден и на карточке, и на фоне.
class _MeAvatar extends StatelessWidget {
  const _MeAvatar(this.name, {required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
      child: Text(_initials(name), style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w600, color: p.onAcc)),
    );
  }
}

String _initials(String name) {
  final w = name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0]).join().toUpperCase();
  return w.isEmpty ? '?' : w;
}

/// Свой профиль наверху: аватар, имя, логин. Пустой профиль зовёт заполнить.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard();

  @override
  Widget build(BuildContext context) {
    final p = context.pal, s = Prefs.i, name = s.myName, login = s.get<String>('me_login');
    return _Card([
      _Tap(
        onTap: () => Navigator.of(context).push(slideRoute(const _AccountPage())),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(children: [
            Hero(tag: 'me-avatar', child: _MeAvatar(name, size: 58)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name.isEmpty ? 'Без имени' : name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: p.text)),
                const SizedBox(height: 2),
                Text(
                  name.isEmpty ? 'Заполните профиль' : login.isEmpty ? 'Добавьте имя пользователя' : '@$login',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: name.isEmpty ? p.acc : p.text2),
                ),
              ]),
            ),
            Icon24(Ic.next, size: 18, color: p.text2),
          ]),
        ),
      ),
    ]);
  }
}

// ——— Разделы, которые работают сразу ———

class _AppearancePage extends StatelessWidget {
  const _AppearancePage();

  @override
  Widget build(BuildContext context) {
    final s = Prefs.i, system = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => _Page(title: 'Оформление', children: [
        const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 0), child: AppearancePicker(center: false)),
        const _Caption('Сообщения'),
        _Card([
          _Label('Размер текста', child: _Segments(const ['Мелкий', 'Обычный', 'Крупный', 'Огромный'], 'text_size')),
          _Label('Углы пузырей', child: _Segments(const ['Острые', 'Обычные', 'Круглые'], 'bubble_round')),
        ]),
        const _Caption('Движение'),
        _Card([
          _Toggle('Меньше анимации', 'reduce_motion',
              sub: system ? 'Уже включено в системе: «Уменьшение движения»' : 'Экраны и уведомления появляются без полёта, корзина и замок не анимируются'),
        ]),
      ]),
    );
  }
}

class _ChatsPage extends StatelessWidget {
  const _ChatsPage();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) => _Page(title: 'Чаты', children: [
          _Card([
            _Toggle('Отправка по Enter', 'enter_sends', sub: 'Выключено — Enter переносит строку, отправка только кнопкой'),
            _Toggle('Вибрация', 'haptics', sub: 'При свайпах, выборе в меню и записи голосовых'),
          ]),
          const _Caption('Голосовые'),
          _Card([_Choice('Скорость', 'voice_speed', {1.0: '1×', 1.5: '1,5×', 2.0: '2×'})]),
          const _Caption('Список чатов'),
          _Card([_Choice('Полный свайп влево', 'full_swipe', const {'archive': 'В архив', 'delete': 'Удалить'})]),
        ]),
      );
}

class _DataPage extends StatefulWidget {
  const _DataPage();

  @override
  State<_DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<_DataPage> {
  int? _bytes;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  /// Кэш — картинки в памяти и временные файлы: записи голосовых, выбранные фото и файлы.
  static Future<Directory?> _tmp() async => kIsWeb ? null : getTemporaryDirectory();

  Future<void> _measure() async {
    var n = PaintingBinding.instance.imageCache.currentSizeBytes;
    try {
      final dir = await _tmp();
      if (dir != null && dir.existsSync()) {
        await for (final f in dir.list(recursive: true, followLinks: false)) {
          if (f is File) n += await f.length();
        }
      }
    } catch (_) {} // что не прочли — не считаем
    if (mounted) setState(() => _bytes = n);
  }

  Future<void> _clear() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    try {
      final dir = await _tmp();
      if (dir != null && dir.existsSync()) {
        await for (final f in dir.list(followLinks: false)) {
          await f.delete(recursive: true).catchError((_) => f);
        }
      }
    } catch (_) {}
    await _measure();
    if (mounted) showToast(context, 'Кэш очищен', icon: Ic.trash);
  }

  static String _size(int b) => b < 1 << 20 ? '${(b / 1024).toStringAsFixed(0)} КБ' : '${(b / (1 << 20)).toStringAsFixed(1).replaceAll('.', ',')} МБ';

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) => _Page(title: 'Данные и память', children: [
        _Card([
          _Line('Кэш', value: _bytes == null ? '…' : _size(_bytes!)),
          _Tap(
            onTap: _bytes == 0 ? null : _clear,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              child: Text('Очистить кэш', style: TextStyle(fontSize: 16, color: _bytes == 0 ? p.text2 : p.acc)),
            ),
          ),
        ]),
        const _Note('Фото и голосовые из чатов скачаются снова, когда их откроют.'),
        const _Caption('Автозагрузка'),
        _Card([
          _Choice('Фото', 'autoload_photo', _autoload),
          _Choice('Голосовые', 'autoload_voice', _autoload),
        ]),
        const _ServerNote(),
      ]),
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) => _Page(title: 'О приложении', children: [
        _Card([
          _Line('Версия', value: _build.isEmpty ? _version : '$_version, альфа $_build'),
        ]),
        const _Caption('Для поддержки'),
        const _Card([_CrashLog()]),
      ]);
}

/// `--dart-define=CRASH_TEST=true`: кнопка, которая роняет экран, — проверить экран сбоя и журнал.
const _crashTest = bool.fromEnvironment('CRASH_TEST');

/// Журнал ошибок: сколько записей, скопировать отчёт для поддержки, очистить.
class _CrashLog extends StatelessWidget {
  const _CrashLog();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ValueListenableBuilder(
      valueListenable: Crash.log,
      builder: (context, log, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Журнал ошибок', style: TextStyle(fontSize: 16, color: p.text)),
          const SizedBox(height: 2),
          Text(
            log.isEmpty ? 'Ошибок не было' : 'Записей: ${log.length}, последняя ${log.last.substring(0, 16).replaceFirst('T', ' в ')}',
            style: TextStyle(fontSize: 14, color: p.text2),
          ),
          Wrap(spacing: 4, children: [
            if (log.isNotEmpty) ...[
              QuietButton('Скопировать отчёт', onTap: () async {
                await Crash.copy();
                if (context.mounted) showToast(context, 'Отчёт скопирован', icon: Ic.copy);
              }),
              QuietButton('Очистить', onTap: Crash.clear),
            ],
            if (_crashTest)
              QuietButton('Проверить сбой', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _Boom()))),
          ]),
        ]),
      ),
    );
  }
}

class _Boom extends StatelessWidget {
  const _Boom();

  @override
  Widget build(BuildContext context) => throw StateError('Проверка экрана сбоя');
}

// ——— Разделы, которые заработают с сервером: значения уже сохраняются на телефоне ———

class _NotificationsPage extends StatelessWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context) {
    final s = Prefs.i;
    String hm(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => _Page(title: 'Уведомления', children: [
        const _ServerNote(top: true),
        const _Caption('Личные чаты'),
        _Card([
          _Toggle('Уведомления', 'n_private'),
          if (s.get<bool>('n_private')) _Toggle('Показывать текст', 'n_private_preview', sub: 'Выключено — только «Новое сообщение» и имя'),
        ]),
        const _Caption('Группы'),
        _Card([
          _Toggle('Уведомления', 'n_groups'),
          if (s.get<bool>('n_groups')) _Toggle('Показывать текст', 'n_groups_preview'),
          _Toggle('Упоминания', 'n_mentions', sub: 'Приходят, даже если группа без звука'),
        ]),
        const _Caption('Тихие часы'),
        _Card([
          _Toggle('Не беспокоить ночью', 'n_quiet', sub: 'Уведомления приходят без звука и вибрации'),
          if (s.get<bool>('n_quiet')) ...[
            _Line('С', value: hm(s.get('n_quiet_from')), onTap: () => _pickTime(context, 'n_quiet_from')),
            _Line('До', value: hm(s.get('n_quiet_to')), onTap: () => _pickTime(context, 'n_quiet_to')),
          ],
        ]),
        const _Caption('На иконке'),
        _Card([_Toggle('Число непрочитанных', 'n_badge')]),
      ]),
    );
  }
}

/// Время в шторке: два колеса, часы и минуты через 5. Сохраняется при закрытии.
Future<void> _pickTime(BuildContext context, String key) async {
  final p = context.pal, s = Prefs.i, start = s.get<int>(key);
  var h = start ~/ 60, m = start % 60 ~/ 5;
  Widget wheel(int count, int at, ValueChanged<int> onPick) => SizedBox(
        width: 72,
        child: ListWheelScrollView.useDelegate(
          controller: FixedExtentScrollController(initialItem: at),
          itemExtent: 40,
          diameterRatio: 1.4,
          perspective: .004,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: (i) {
            onPick(i % count);
            Haptic.selectionClick();
          },
          childDelegate: ListWheelChildLoopingListDelegate(children: [
            for (var i = 0; i < count; i++)
              Center(
                child: Text((count == 24 ? i : i * 5).toString().padLeft(2, '0'),
                    style: TextStyle(fontSize: 22, color: p.text, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
          ]),
        ),
      );
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.surface,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: SizedBox(
        height: 220,
        child: Stack(alignment: Alignment.center, children: [
          // Полоса выбранного значения за колёсами.
          Container(
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 24),
            decoration: BoxDecoration(color: p.text.withValues(alpha: .07), borderRadius: BorderRadius.circular(12)),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            wheel(24, h, (v) => h = v),
            Text(':', style: TextStyle(fontSize: 22, color: p.text)),
            wheel(12, m, (v) => m = v),
          ]),
        ]),
      ),
    ),
  );
  s.set(key, h * 60 + m * 5);
}

class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) => _Page(title: 'Конфиденциальность', children: [
          const _ServerNote(top: true),
          const _Caption('Кто видит'),
          _Card([
            _Choice('Время в сети', 'p_last_seen', _who),
            _Choice('Фото профиля', 'p_photo', _who),
          ]),
          const _Caption('Кто может'),
          _Card([
            _Choice('Писать мне', 'p_messages', const {'all': 'Все', 'contacts': 'Мои контакты'}),
            _Choice('Добавлять в группы', 'p_groups', _who),
          ]),
          _Card([
            _Toggle('Отчёты о прочтении', 'p_read', sub: 'Выключено — собеседники не видят, что вы прочитали, и вы не видите их прочтений'),
          ]),
          _Card([
            _Nav(Ic.shield, 'Заблокированные', value: '0', onTap: () => Navigator.of(context).push(slideRoute(const _BlockedPage()))),
          ]),
        ]),
      );
}

class _BlockedPage extends StatelessWidget {
  const _BlockedPage();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return _Page(title: 'Заблокированные', children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 0),
        child: Column(children: [
          Icon24(Ic.shield, size: 40, color: p.text2, stroke: 1.5),
          const SizedBox(height: 14),
          Text('Пока никого', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(height: 6),
          Text(
            'Заблокировать человека можно в его профиле. Он не сможет писать вам и не увидит, когда вы в сети.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.4, color: p.text2),
          ),
        ]),
      ),
    ]);
  }
}

class _DevicesPage extends StatelessWidget {
  const _DevicesPage();

  static String get _device => kIsWeb
      ? 'Браузер'
      : switch (defaultTargetPlatform) {
          TargetPlatform.iOS => 'iPhone',
          TargetPlatform.android => 'Android',
          TargetPlatform.macOS => 'Mac',
          TargetPlatform.windows => 'Windows',
          _ => 'Компьютер',
        };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final os = kIsWeb ? 'Galinka для веба' : '${Platform.operatingSystem == 'ios' ? 'iOS' : Platform.operatingSystem} ${Platform.operatingSystemVersion.split(' ').firstWhere((w) => w.contains(RegExp(r'\d')), orElse: () => '')}';
    return _Page(title: 'Устройства', children: [
      const _Caption('Это устройство'),
      _Card([
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(children: [
            _Badge(Ic.phone),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$_device · Galinka $_version', style: TextStyle(fontSize: 16, color: p.text)),
                const SizedBox(height: 2),
                Text('${os.trim()} · в сети', style: TextStyle(fontSize: 14, color: p.text2)),
              ]),
            ),
          ]),
        ),
      ]),
      const _Note('Здесь появятся другие телефоны и компьютеры, на которых вы войдёте в Galinka. Любой из них можно будет отключить.'),
    ]);
  }
}

/// Свой профиль: имя, имя пользователя, о себе. Внизу — удаление аккаунта.
class _AccountPage extends StatefulWidget {
  const _AccountPage();

  @override
  State<_AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<_AccountPage> {
  final s = Prefs.i;
  late final _name = TextEditingController(text: s.myName);
  late final _login = TextEditingController(text: s.get<String>('me_login'));
  late final _about = TextEditingController(text: s.get<String>('me_about'));

  @override
  void dispose() {
    _name.dispose();
    _login.dispose();
    _about.dispose();
    super.dispose();
  }

  /// Имя пользователя: латиница, цифры и «_», от 5 до 32 знаков.
  String? get _loginError {
    final v = _login.text;
    if (v.isEmpty) return null;
    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(v)) return 'Только латинские буквы, цифры и «_»';
    if (v.length < 5) return 'Не короче 5 знаков';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget field(String label, TextEditingController c, String key, {String? hint, String? prefix, String? error, int maxLines = 1, int? max}) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 13, color: p.text2)),
            TextField(
              controller: c,
              maxLines: maxLines,
              minLines: 1,
              maxLength: max,
              style: TextStyle(fontSize: 16, color: p.text),
              cursorColor: p.text,
              onChanged: (v) {
                setState(() {});
                if (key != 'me_login' || _loginError == null) s.set(key, v.trim());
              },
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                counterText: '',
                hintText: hint,
                hintStyle: TextStyle(color: p.text2.withValues(alpha: .7)),
                prefixText: prefix,
                prefixStyle: TextStyle(fontSize: 16, color: p.text2),
                contentPadding: const EdgeInsets.only(top: 6, bottom: 2),
              ),
            ),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(error, style: const TextStyle(fontSize: 13, color: danger))),
          ]),
        );
    return _Page(title: 'Профиль', children: [
      const SizedBox(height: 8),
      Center(child: Hero(tag: 'me-avatar', child: _MeAvatar(_name.text, size: 96))),
      const SizedBox(height: 16),
      _Card([
        field('Имя', _name, 'me_name', hint: 'Как вас зовут', max: 64),
        field('Имя пользователя', _login, 'me_login', prefix: '@', hint: 'login', error: _loginError, max: 32),
        field('О себе', _about, 'me_about', hint: 'Пара слов о себе', maxLines: 3, max: 140),
      ]),
      const _Note('По имени пользователя вас смогут найти и написать, не зная телефона.'),
      const _ServerNote(),
      _Card([
        _Nav(Ic.trash, 'Удалить аккаунт', red: true, onTap: () => _confirm(
              context,
              title: 'Удалить аккаунт?',
              text: 'Профиль, чаты и настройки на этом телефоне будут удалены. Отменить это нельзя.',
              action: 'Удалить',
              onYes: () async {
                await Prefs.i.reset();
                if (context.mounted) _leave(context);
              },
            )),
      ]),
    ]);
  }
}

// ——— Детали экрана ———

/// Экран раздела: «Назад», заголовок, список карточек.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Row(children: [
              TapIcon(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text))),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(top: 4, bottom: 32 + MediaQuery.paddingOf(context).bottom),
              children: children,
            ),
          ),
        ]),
      ),
    );
  }
}

/// Карточка группы строк; между строками — тонкая линия с отступом под иконку.
class _Card extends StatelessWidget {
  const _Card(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, thickness: .5, indent: 16, color: p.line),
          children[i],
        ],
      ]),
    );
  }
}

/// Нажимаемая строка: темнеет под пальцем.
class _Tap extends StatelessWidget {
  const _Tap({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, highlightColor: context.pal.text.withValues(alpha: .07), child: child),
      );
}

/// Иконка раздела в мягком квадрате цвета акцента.
class _Badge extends StatelessWidget {
  const _Badge(this.icon, {this.red = false});

  final String icon;
  final bool red;

  @override
  Widget build(BuildContext context) {
    final c = red ? danger : context.pal.acc;
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(9)),
      child: Icon24(icon, size: 19, color: c),
    );
  }
}

/// Строка-переход в раздел: иконка, название, текущее значение и шеврон.
class _Nav extends StatelessWidget {
  const _Nav(this.icon, this.label, {required this.onTap, this.value, this.red = false});

  final String icon, label;
  final String? value;
  final VoidCallback onTap;
  final bool red;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return _Tap(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Row(children: [
          _Badge(icon, red: red),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: TextStyle(fontSize: 16, color: red ? danger : p.text))),
          if (value != null) Text(value!, style: TextStyle(fontSize: 15, color: p.text2)),
          if (!red) ...[const SizedBox(width: 6), Icon24(Ic.next, size: 16, color: p.text2)],
        ]),
      ),
    );
  }
}

/// Строка «название — значение»; с [onTap] — нажимается.
class _Line extends StatelessWidget {
  const _Line(this.label, {required this.value, this.onTap});

  final String label, value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 16, color: p.text))),
        Text(value, style: TextStyle(fontSize: 15, color: onTap == null ? p.text2 : p.acc, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
    return onTap == null ? row : _Tap(onTap: onTap, child: row);
  }
}

/// Тумблер настройки [pref] с подписью-пояснением. Нажимается вся строка.
class _Toggle extends StatelessWidget {
  const _Toggle(this.label, this.pref, {this.sub});

  final String label, pref;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, s = Prefs.i, on = s.get<bool>(pref);
    void flip() {
      s.set(pref, !on);
      Haptic.selectionClick();
    }

    return MergeSemantics(
      child: _Tap(
        onTap: flip,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontSize: 16, color: p.text)),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  Text(sub!, style: TextStyle(fontSize: 13, height: 1.3, color: p.text2)),
                ],
              ]),
            ),
            const SizedBox(width: 8),
            Switch.adaptive(value: on, onChanged: (_) => flip(), activeTrackColor: p.acc, activeThumbColor: p.onAcc),
          ]),
        ),
      ),
    );
  }
}

/// Выбор одного из вариантов [options] для [pref]: значение справа, варианты — в шторке с галочкой.
class _Choice<T extends Object> extends StatelessWidget {
  const _Choice(this.label, this.pref, this.options);

  final String label, pref;
  final Map<T, String> options;

  @override
  Widget build(BuildContext context) {
    final s = Prefs.i, now = s.get<T>(pref);
    return _Line(label, value: options[now] ?? '', onTap: () async {
      final p = context.pal;
      final picked = await showModalBottomSheet<T>(
        context: context,
        backgroundColor: p.surface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (sheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
            ),
            for (final MapEntry(:key, :value) in options.entries)
              _Tap(
                onTap: () => Navigator.of(sheet).pop(key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(children: [
                    Expanded(child: Text(value, style: TextStyle(fontSize: 16, color: p.text))),
                    if (key == now) Icon24(Ic.check, size: 20, color: p.acc, stroke: 2.2),
                  ]),
                ),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      );
      if (picked != null && picked != now) s.set(pref, picked);
    });
  }
}

/// Подпись над полосой выбора внутри карточки: «Размер текста» и под ним варианты.
class _Label extends StatelessWidget {
  const _Label(this.label, {required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: TextStyle(fontSize: 16, color: context.pal.text)),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

/// Варианты-сегменты для числовой настройки [pref] (индекс варианта).
class _Segments extends StatelessWidget {
  const _Segments(this.labels, this.pref);

  final List<String> labels;
  final String pref;

  @override
  Widget build(BuildContext context) =>
      Segmented(labels: labels, index: Prefs.i.get<int>(pref), onChanged: (i, _) => Prefs.i.set(pref, i));
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 22, 32, 0),
        child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.pal.text2)),
      );
}

/// Пояснение под карточкой.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
        child: Text(text, style: TextStyle(fontSize: 13, height: 1.35, color: context.pal.text2)),
      );
}

/// Честная пометка на разделах, которым нужен сервер.
class _ServerNote extends StatelessWidget {
  const _ServerNote({this.top = false});

  final bool top;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      margin: EdgeInsets.fromLTRB(16, top ? 8 : 16, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon24(Ic.info, size: 18, color: p.text2),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Сохраняется на этом телефоне. Начнёт действовать, когда Galinka подключится к серверу.',
            style: TextStyle(fontSize: 13, height: 1.35, color: p.text2),
          ),
        ),
      ]),
    );
  }
}

/// Подтверждение опасного действия в шторке: заголовок, что случится, красная кнопка и «Отмена».
Future<void> _confirm(BuildContext context, {required String title, required String text, required String action, required VoidCallback onYes}) async {
  final p = context.pal;
  final yes = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: p.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 15, height: 1.4, color: p.text2)),
          const SizedBox(height: 22),
          Press(
            scale: .97,
            child: TextButton(
              onPressed: () => Navigator.of(sheet).pop(true),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
                backgroundColor: danger.withValues(alpha: .14),
                foregroundColor: danger,
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                splashFactory: NoSplash.splashFactory,
              ),
              child: Text(action),
            ),
          ),
          const SizedBox(height: 6),
          Pill('Отмена', onTap: () => Navigator.of(sheet).pop(false)),
        ]),
      ),
    ),
  );
  if (yes ?? false) onYes();
}
