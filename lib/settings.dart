import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, LengthLimitingTextInputFormatter;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'appearance.dart';
import 'attach.dart';
import 'crash.dart';
import 'guide.dart';
import 'home.dart';
import 'icons.dart';
import 'intro.dart';
import 'keys.dart';
import 'live.dart';
import 'media.dart';
import 'prefs.dart';
import 'session.dart';
import 'theme.dart';
import 'wallpaper.dart';
import 'widgets.dart';

/// Версия и номер сборки приходят из сборки альфы (`--dart-define`), в локальном запуске — «dev».
const _version = String.fromEnvironment('VERSION', defaultValue: 'dev');
const _build = String.fromEnvironment('BUILD');

/// Варианты «кто может»: общие для разделов конфиденциальности.
const _who = {'all': 'Все', 'contacts': 'Мои контакты', 'nobody': 'Никто'};
/// То же для сервера: «контактов» он не знает.
const _whoLive = {'all': 'Все', 'nobody': 'Никто'};
const _autoload = {'all': 'Всегда', 'wifi': 'Только по Wi-Fi', 'never': 'Никогда'};

/// Настройки: карточка профиля, разделы списком, «Выйти». Каждый раздел — свой экран.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.tab = false});

  /// Раздел нижнего меню: крупный заголовок без «Назад», снизу место под меню.
  final bool tab;

  @override
  Widget build(BuildContext context) {
    final a = context.appearance, s = Prefs.i, keys = Live.i?.keys;
    void go(Widget page) => Navigator.of(context).push(slideRoute(page));
    return ListenableBuilder(
      listenable: Listenable.merge([s, keys]),
      builder: (context, _) => _Page(
        title: 'Настройки',
        tab: tab,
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
            _Nav(Ic.phone, 'Устройства', onTap: () => go(const _DevicesPage())),
            if (keys != null && keys.state != KeyState.unknown)
              _Nav(Ic.lock, 'Код восстановления',
                  value: keys.state == KeyState.locked ? 'Введите' : keys.saved ? null : 'Сохраните', onTap: () => go(RecoveryPage(keys))),
          ]),
          _Card([
            _Nav(Ic.info, 'О приложении', value: _version, onTap: () => go(const _AboutPage())),
          ]),
          _Card([
            _Nav(Ic.logout, 'Выйти', red: true, onTap: () => confirm(
                  context,
                  title: 'Выйти из Galinka?',
                  text: keys?.state == KeyState.ready && !keys!.saved
                      ? 'Код восстановления не сохранён. Без него зашифрованные чаты на этом аккаунте не открыть. Сохраните код и потом выходите.'
                      : Live.i?.unsent ?? false
                      ? 'Есть неотправленные сообщения: при выходе они пропадут. Настройки останутся на телефоне.'
                      : 'Настройки останутся на телефоне. Войти можно будет снова с того же экрана.',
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
  unawaited(Live.signOut());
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
    final p = context.pal, live = Live.i;
    Widget circle(String? photo) => SizedBox.square(
          dimension: size,
          child: Stack(fit: StackFit.expand, children: [
            Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
              child: Text(_initials(name), style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w600, color: p.onAcc)),
            ),
            if (photo != null) AvatarPhoto(photo),
          ]),
        );
    return live == null ? circle(null) : ListenableBuilder(listenable: live, builder: (_, _) => circle(live.me['avatar'] as String?));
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

/// «Оформление»: сверху закреплено живое превью переписки, под ним — выбор. Любое изменение
/// плавно перетекает в превью: тема раскрывается кругом от пальца, текст растёт, углы скругляются.
class _AppearancePage extends StatelessWidget {
  const _AppearancePage();

  @override
  Widget build(BuildContext context) {
    final p = context.pal, a = context.appearance;
    final system = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    return _Page(
      title: 'Оформление',
      top: const _LivePreview(),
      children: [
        const _Caption('Тема'),
        const Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, 0), child: _ThemeCards()),
        const _Caption('Цвет'),
        _Card([
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const AccentSwatches(),
              const SizedBox(height: 8),
              Text(a.accent.name, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text2)),
            ]),
          ),
        ]),
        const _Caption('Фон чата'),
        const _WallpaperTiles(),
        const _Caption('Размер текста'),
        const _Card([_TextSizeSlider()]),
        const _Caption('Углы сообщений'),
        const Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, 0), child: _CornerTiles()),
        const _Caption('Движение'),
        _Card([
          _Toggle('Меньше анимации', 'reduce_motion',
              sub: system ? 'Уже включено в системе: «Уменьшение движения»' : 'Экраны и уведомления появляются без полёта, корзина и замок не анимируются'),
        ]),
        const _Caption('Нижнее меню'),
        _Card([
          const _Toggle('Подпись раздела', 'bar_labels', sub: 'Название рядом с иконкой выбранного раздела'),
          _Choice('Выбранный раздел', 'bar_fill', const {'accent': 'Цвет акцента', 'gradient': 'Градиент', 'contrast': 'Контраст'}),
          const _Toggle('Стекло', 'bar_glass', sub: 'Список просвечивает сквозь меню'),
          _Choice('Круглая кнопка', 'bar_action', const {'new': 'Новый чат', 'search': 'Поиск', 'none': 'Без кнопки'}),
        ]),
      ],
    );
  }
}

Duration get _morph => Motion.long;

/// Кусочек переписки ровно как в чате: тема, цвет, размер текста и углы пузырей.
class _LivePreview extends StatelessWidget {
  const _LivePreview();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final p = context.pal, r = Prefs.i.bubbleRadius, size = Prefs.i.textSize, tail = math.min(5.0, r);
          Widget bubble(String text, String time, {bool out = false}) {
            final fg = out ? p.onAcc : p.text, meta = out ? p.onAcc.withValues(alpha: .62) : p.text2;
            return Align(
              alignment: out ? Alignment.centerRight : Alignment.centerLeft,
              child: AnimatedContainer(
                duration: _morph,
                curve: Motion.screen,
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.fromLTRB(12, 7, 10, 6),
                constraints: const BoxConstraints(maxWidth: 250),
                decoration: BoxDecoration(
                  color: out ? p.acc : p.bubbleIn,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(r),
                    topRight: Radius.circular(r),
                    bottomLeft: Radius.circular(out ? r : tail),
                    bottomRight: Radius.circular(out ? tail : r),
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Flexible(
                    child: AnimatedDefaultTextStyle(
                      duration: _morph,
                      curve: Motion.screen,
                      style: TextStyle(fontFamily: 'Golos Text', fontSize: size, height: 1.3, color: fg),
                      child: Text(text),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(time, style: TextStyle(fontSize: 11, color: meta)),
                ]),
              ),
            );
          }

          return Container(
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line2)),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p.bubbleIn, shape: BoxShape.circle),
                    child: Text('Д', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text)),
                  ),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Денис', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.2, color: p.text)),
                    Text('в сети', style: TextStyle(fontSize: 12, color: p.acc)),
                  ]),
                ]),
              ),
              Divider(height: 1, thickness: .5, color: p.line),
              AnimatedSize(
                duration: _morph,
                curve: Motion.screen,
                alignment: Alignment.topCenter,
                child: Stack(children: [
                  const Positioned.fill(child: ChatBackdrop()),
                  Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: Column(children: [
                    bubble('Кто в субботу на дачу?', '18:02'),
                    bubble('Я за! Возьму гитару', '18:03', out: true),
                    bubble('Тогда в 10 у станции', '18:04'),
                  ]),
                ),
                ]),
              ),
            ]),
          );
        },
      );
}

/// Три карточки-миниатюры темы. Нажатие раскрывает новую тему кругом от пальца.
class _ThemeCards extends StatelessWidget {
  const _ThemeCards();

  @override
  Widget build(BuildContext context) {
    final a = context.appearance, platform = MediaQuery.platformBrightnessOf(context);
    Widget card(ThemeChoice t, String label) => Expanded(
          child: _ThemeCard(
            choice: t,
            label: label,
            selected: a.theme == t,
            onTap: (at) {
              Haptic.selectionClick();
              a.setTheme(t, from: at, platform: platform);
            },
          ),
        );
    return Row(children: [
      card(ThemeChoice.dark, 'Тёмная'),
      const SizedBox(width: 10),
      card(ThemeChoice.light, 'Светлая'),
      const SizedBox(width: 10),
      card(ThemeChoice.system, 'Как в системе'),
    ]);
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.choice, required this.label, required this.selected, required this.onTap});

  final ThemeChoice choice;
  final String label;
  final bool selected;
  final ValueChanged<Offset> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, accent = context.appearance.accent;
    // Маленькая переписка в цветах темы [b]: два пузыря собеседника и свой.
    Widget mini(Brightness b) {
      final q = Palette.of(b, accent.forBrightness(b));
      Widget bar(double w, Color c, Alignment at) => Align(
            alignment: at,
            child: Container(width: w, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5))),
          );
      return Container(
        color: q.bg,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          bar(36, q.bubbleIn, Alignment.centerLeft),
          const SizedBox(height: 5),
          bar(44, q.acc, Alignment.centerRight),
          const SizedBox(height: 5),
          bar(26, q.bubbleIn, Alignment.centerLeft),
        ]),
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: 'Тема: $label',
      excludeSemantics: true,
      child: Press(
        scale: .96,
        child: GestureDetector(
          onTapUp: (d) => onTap(d.globalPosition),
          child: Column(children: [
            AnimatedContainer(
              duration: Motion.medium,
              curve: Motion.screen,
              height: 92,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: selected ? p.acc : p.line2, width: selected ? 2 : 1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: choice == ThemeChoice.system
                    ? Stack(fit: StackFit.expand, children: [mini(Brightness.dark), ClipPath(clipper: const _Diagonal(), child: mini(Brightness.light))])
                    : mini(choice == ThemeChoice.dark ? Brightness.dark : Brightness.light),
              ),
            ),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedSwitcher(
                duration: Motion.short,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: selected ? Padding(padding: const EdgeInsets.only(right: 4), child: Icon24(Ic.check, size: 15, color: p.acc, stroke: 2.4)) : const SizedBox(),
              ),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w600 : FontWeight.w400, color: selected ? p.text : p.text2)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Правый нижний треугольник: «Как в системе» — наполовину тёмная, наполовину светлая.
class _Diagonal extends CustomClipper<Path> {
  const _Diagonal();

  @override
  Path getClip(Size s) => Path()
    ..moveTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(_Diagonal old) => false;
}

/// Размер текста ползунком с четырьмя шагами: маленькая «А» слева, большая справа, название шага над ним.
class _TextSizeSlider extends StatelessWidget {
  const _TextSizeSlider();

  static const _names = ['Мелкий', 'Обычный', 'Крупный', 'Огромный'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final p = context.pal, i = Prefs.i.get<int>('text_size');
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Column(children: [
              AnimatedSwitcher(
                duration: Motion.short,
                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a), child: c)),
                child: Text(_names[i], key: ValueKey(i), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
              ),
              Row(children: [
                Text('А', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      activeTrackColor: p.acc,
                      inactiveTrackColor: p.line2,
                      thumbColor: p.acc,
                      overlayColor: p.acc.withValues(alpha: .12),
                      activeTickMarkColor: p.onAcc.withValues(alpha: .7),
                      inactiveTickMarkColor: p.text2,
                      tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2.5),
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 2),
                      showValueIndicator: ShowValueIndicator.never,
                    ),
                    child: Slider(
                      value: i.toDouble(),
                      max: 3,
                      divisions: 3,
                      semanticFormatterCallback: (v) => _names[v.round()],
                      onChanged: (v) {
                        if (v.round() == i) return;
                        Haptic.selectionClick();
                        Prefs.i.set('text_size', v.round());
                      },
                    ),
                  ),
                ),
                Text('А', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: p.text2)),
              ]),
            ]),
          );
        },
      );
}

/// Углы сообщений плитками: на каждой нарисован пузырь с такими углами.
class _CornerTiles extends StatelessWidget {
  const _CornerTiles();

  static const _names = ['Острые', 'Мягкие', 'Круглые'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final p = context.pal, now = Prefs.i.get<int>('bubble_round');
          Widget tile(int i) {
            final on = i == now, r = Prefs.bubbleRadii[i] * .62;
            return Expanded(
              child: Semantics(
                button: true,
                selected: on,
                label: 'Углы: ${_names[i]}',
                excludeSemantics: true,
                child: Press(
                  scale: .96,
                  child: GestureDetector(
                    onTap: () {
                      if (on) return;
                      Haptic.selectionClick();
                      Prefs.i.set('bubble_round', i);
                    },
                    child: AnimatedContainer(
                      duration: Motion.medium,
                      curve: Motion.screen,
                      height: 84,
                      decoration: BoxDecoration(
                        color: on ? p.acc.withValues(alpha: .1) : p.bubbleIn,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: on ? p.acc : Colors.transparent, width: 2),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        AnimatedContainer(
                          duration: Motion.medium,
                          width: 52,
                          height: 26,
                          decoration: BoxDecoration(
                            color: on ? p.acc : p.text2.withValues(alpha: .45),
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(r),
                              topRight: Radius.circular(r),
                              bottomLeft: Radius.circular(r),
                              bottomRight: Radius.circular(math.min(3.0, r)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(_names[i], style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? p.text : p.text2)),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          }

          return Row(children: [tile(0), const SizedBox(width: 10), tile(1), const SizedBox(width: 10), tile(2)]);
        },
      );
}

/// Плитки фонов в ленте: в каждой тот же фон мельче и два пузыря. «Своё фото» открывает выбор снимка.
class _WallpaperTiles extends StatelessWidget {
  const _WallpaperTiles();

  Future<void> _photo(BuildContext context) async {
    try {
      await Wallpaper.pickPhoto();
    } catch (_) {
      if (context.mounted) showToast(context, 'Не получилось открыть снимок', icon: Ic.image);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final p = context.pal, now = Prefs.i.get<String>('chat_bg'), photo = Prefs.i.get<String>('chat_bg_photo');
          Widget tile(String id) {
            final on = id == now, empty = id == 'photo' && photo.isEmpty;
            Widget bar(double w, Color c, Alignment at) => Align(
                  alignment: at,
                  child: Container(width: w, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5))),
                );
            return Semantics(
              button: true,
              selected: on,
              label: 'Фон: ${Wallpaper.names[id]}',
              excludeSemantics: true,
              child: Press(
                scale: .96,
                child: GestureDetector(
                  onTap: () {
                    Haptic.selectionClick();
                    // Фото выбирается заново и по повторному нажатию на уже выбранное.
                    if (id == 'photo' && (empty || on)) {
                      _photo(context);
                    } else if (!on) {
                      Prefs.i.set('chat_bg', id);
                    }
                  },
                  child: SizedBox(
                    width: 76,
                    child: Column(children: [
                      AnimatedContainer(
                        duration: Motion.medium,
                        curve: Motion.screen,
                        height: 112,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: on ? p.acc : p.line2, width: on ? 2 : 1),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: ColoredBox(
                            color: p.bg,
                            child: Stack(fit: StackFit.expand, children: [
                              Backdrop(id, photo: photo, scale: .6),
                              if (empty)
                                Center(child: Icon24(Ic.image, size: 26, color: p.text2))
                              else
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                                    bar(34, p.bubbleIn, Alignment.centerLeft),
                                    const SizedBox(height: 5),
                                    bar(40, p.acc, Alignment.centerRight),
                                    const SizedBox(height: 10),
                                  ]),
                                ),
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(Wallpaper.names[id]!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? p.text : p.text2)),
                    ]),
                  ),
                ),
              ),
            );
          }

          return SizedBox(
            height: 154,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              itemCount: Wallpaper.choices.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => tile(Wallpaper.choices[i]),
            ),
          );
        },
      );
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
    await Media.clear();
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
        // Настоящие вложения пока грузятся, когда их видно: выбирать нечего.
        if (Live.i == null) ...[
          const _Caption('Автозагрузка'),
          _Card([
            _Choice('Фото', 'autoload_photo', _autoload),
            _Choice('Голосовые', 'autoload_voice', _autoload),
          ]),
          const _ServerNote(),
        ],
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

// ——— Разделы, общие для всех устройств: после входа их ведёт сервер, без входа значения лежат на телефоне ———

/// Сервер не принял настройку: тумблер уже вернулся назад, остаётся сказать почему.
class _Refusals extends StatefulWidget {
  const _Refusals({required this.child});

  final Widget child;

  @override
  State<_Refusals> createState() => _RefusalsState();
}

class _RefusalsState extends State<_Refusals> {
  late final _sub = Live.i?.events.where((e) => e['type'] == 'settings').listen((e) => mounted ? showToast(context, e['error'] as String, icon: Ic.info) : null);

  @override
  void initState() {
    super.initState();
    _sub;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _NotificationsPage extends StatelessWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context) {
    final s = Prefs.i, live = Live.i != null;
    String hm(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
    return _Refusals(child: ListenableBuilder(
      listenable: s,
      builder: (context, _) => _Page(title: 'Уведомления', children: [
        if (live) ...[
          const _Note('Эти настройки общие для всех ваших устройств. Сама эта версия Galinka уведомлений пока не присылает.'),
          _Card([
            _Toggle('Личные чаты', 'n_private'),
            _Toggle('Группы', 'n_groups'),
          ]),
          _Card([
            _Choice('Что видно', 'n_preview', const {'full': 'Имя и текст', 'sender': 'Только имя', 'none': 'Ничего'}),
            _Choice('Упоминания', 'n_mention_from', const {'all': 'От всех', 'known': 'От знакомых', 'none': 'Выключены'}),
          ]),
          const _Note('Упоминания приходят, даже если группа без звука. Знакомые — те, с кем у вас есть личный чат.'),
        ] else ...[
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
        ],
        const _Caption('Тихие часы'),
        _Card([
          _Toggle('Не беспокоить ночью', 'n_quiet', sub: 'Уведомления приходят без звука и вибрации'),
          if (s.get<bool>('n_quiet')) ...[
            _Line('С', value: hm(s.get('n_quiet_from')), onTap: () => _pickTime(context, 'n_quiet_from')),
            _Line('До', value: hm(s.get('n_quiet_to')), onTap: () => _pickTime(context, 'n_quiet_to')),
          ],
        ]),
        if (!live) ...[
          const _Caption('На иконке'),
          _Card([_Toggle('Число непрочитанных', 'n_badge')]),
        ],
      ]),
    ));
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
  await showGlassSheet<void>(context, handle: true, builder: (sheet) => SafeArea(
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
  Widget build(BuildContext context) => Live.i != null
      ? _Refusals(child: _Page(title: 'Конфиденциальность', children: [
          const _Caption('Кто видит'),
          _Card([_Choice('Время в сети', 'p_last_seen', _whoLive)]),
          const _Note('Скроете своё — перестанете видеть и чужое: у всех будет «был(а) недавно».'),
          const _Caption('Кто может'),
          _Card([_Choice('Добавлять в группы', 'p_groups', _whoLive)]),
          const _Note('«Никто» — в группу вас смогут только пригласить ссылкой.'),
          const _Caption('Вход'),
          _Card([_Nav(Ic.lock, 'Сменить пароль', onTap: () => Navigator.of(context).push(slideRoute(const _PasswordPage())))]),
        ]))
      : ListenableBuilder(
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

/// Смена пароля. Остальные устройства после неё входят заново.
class _PasswordPage extends StatefulWidget {
  const _PasswordPage();

  @override
  State<_PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<_PasswordPage> {
  final _now = TextEditingController(), _next = TextEditingController();
  String? _error;
  bool _busy = false, _seen = false;

  @override
  void dispose() {
    _now.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    // Правила те же, что при регистрации.
    if (_next.text.length < 10) return setState(() => _error = 'Новый пароль короче 10 знаков');
    if (_next.text == _now.text) return setState(() => _error = 'Новый пароль совпадает с текущим');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Live.i!.changePassword(_now.text, _next.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(context, 'Пароль изменён', icon: Ic.check);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget field(String label, TextEditingController c, String hint) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 13, color: p.text2)),
            TextField(
              controller: c,
              enabled: !_busy,
              obscureText: !_seen,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: [hint],
              inputFormatters: [LengthLimitingTextInputFormatter(128)],
              textInputAction: c == _now ? TextInputAction.next : TextInputAction.done,
              onSubmitted: c == _now ? null : (_) => _save(),
              style: TextStyle(fontSize: 16, color: p.text),
              cursorColor: p.text,
              decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.only(top: 6, bottom: 2)),
            ),
          ]),
        );
    return _Page(title: 'Сменить пароль', children: [
      AutofillGroup(
        child: _Card([
          field('Текущий пароль', _now, AutofillHints.password),
          field('Новый пароль', _next, AutofillHints.newPassword),
        ]),
      ),
      if (_error case final e?)
        Padding(padding: const EdgeInsets.fromLTRB(32, 8, 32, 0), child: Text(e, style: const TextStyle(fontSize: 13, height: 1.35, color: danger)))
      else
        const _Note('Не короче 10 знаков. На остальных устройствах нужно будет войти заново.'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
        child: Column(children: [
          Pill(_busy ? 'Меняем…' : 'Сменить пароль', primary: true, onTap: _save),
          const SizedBox(height: 4),
          QuietButton(_seen ? 'Скрыть пароли' : 'Показать пароли', onTap: () => setState(() => _seen = !_seen)),
        ]),
      ),
    ]);
  }
}

/// Где выполнен вход. Чужой или забытый сеанс завершается отсюда.
class _DevicesPage extends StatefulWidget {
  const _DevicesPage();

  @override
  State<_DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<_DevicesPage> {
  /// null — ещё не пришли; у «Без входа» так и остаётся.
  List<Json>? _all;
  String? _failed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed != null) setState(() => _failed = null);
    try {
      final all = await Live.i?.sessions();
      if (mounted) setState(() => _all = all);
    } on ApiError catch (e) {
      if (mounted) setState(() => _failed = e.message);
    }
  }

  Future<void> _end(String? id) async {
    try {
      await Live.i!.endSession(id);
      if (mounted) showToast(context, id == null ? 'Остальные сеансы завершены' : 'Сеанс завершён', icon: Ic.check);
    } on ApiError catch (e) {
      if (mounted) showToast(context, e.message, icon: Ic.info);
    }
    await _load();
  }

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
    final p = context.pal, others = [for (final s in _all ?? const <Json>[]) if (s['current'] != true) s];
    // Веб знает о своём устройстве только то, что браузер сказал серверу.
    final here = !kIsWeb ? null : switch (_all?.where((s) => s['current'] == true).firstOrNull) { final s? => deviceOf(s['user_agent'] as String? ?? ''), _ => null };
    final os = kIsWeb ? 'Galinka для веба' : '${Platform.operatingSystem == 'ios' ? 'iOS' : Platform.operatingSystem} ${Platform.operatingSystemVersion.split(' ').firstWhere((w) => w.contains(RegExp(r'\d')), orElse: () => '')}';
    Widget row(String icon, String name, String about, {VoidCallback? onEnd}) => Padding(
          padding: EdgeInsets.fromLTRB(14, 12, onEnd == null ? 16 : 4, 12),
          child: Row(children: [
            _Badge(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(fontSize: 16, color: p.text)),
                const SizedBox(height: 2),
                Text(about, style: TextStyle(fontSize: 14, color: p.text2)),
              ]),
            ),
            if (onEnd != null) TapIcon(tooltip: 'Завершить сеанс: $name', onPressed: onEnd, icon: Icon24(Ic.close, size: 20, color: p.text2)),
          ]),
        );
    return _Page(title: 'Устройства', children: [
      const _Caption('Это устройство'),
      _Card([row(kIsWeb || defaultTargetPlatform.isDesktop ? Ic.screen : Ic.phone, '${here?.name ?? _device} · Galinka $_version', '${here?.about ?? os.trim()} · в сети')]),
      if (_failed case final e?) ...[
        _Note(e),
        Center(child: QuietButton('Попробовать ещё раз', onTap: _load)),
      ] else if (others.isNotEmpty) ...[
        const _Caption('Другие устройства'),
        _Card([
          for (final s in others)
            if (deviceOf(s['user_agent'] as String? ?? '') case final d)
              row(d.phone ? Ic.phone : Ic.screen, d.name, '${d.about} · ${whenText(DateTime.parse(s['last_seen_at'] as String))}',
                  onEnd: () => confirm(context,
                      title: 'Завершить сеанс?', text: '${d.name}: чтобы вернуться в Galinka, там нужно будет войти заново.', action: 'Завершить', onYes: () => _end(s['id'] as String))),
        ]),
        _Card([
          _Nav(Ic.logout, 'Завершить все остальные', red: true, onTap: () => confirm(context,
              title: 'Завершить все остальные сеансы?', text: 'Вы останетесь в Galinka только на этом устройстве.', action: 'Завершить', onYes: () => _end(null))),
        ]),
        const _Note('Видите незнакомое устройство? Завершите его сеанс и смените пароль в разделе «Конфиденциальность».'),
      ] else if (_all != null || Live.i == null)
        const _Note('Здесь появятся другие телефоны и компьютеры, на которых вы войдёте в Galinka. Любой из них можно будет отключить.'),
    ]);
  }
}

extension on TargetPlatform {
  bool get isDesktop => this == TargetPlatform.macOS || this == TargetPlatform.windows || this == TargetPlatform.linux;
}

/// Код восстановления: показать и отметить сохранённым, а на новом устройстве — ввести.
class RecoveryPage extends StatefulWidget {
  const RecoveryPage(this.keys, {super.key});

  final Keys keys;

  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  final _typed = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy) return;
    if (RecoveryCode.read(_typed.text) == null) {
      return setState(() => _error = 'В коде опечатка или не хватает знаков. В нём 28 букв и цифр.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      if (!await widget.keys.unlock(_typed.text)) error = 'Этот код от другого аккаунта. Проверьте, тот ли код вы взяли.';
    } on ApiError catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Не получилось сохранить ключи на телефоне. Попробуйте ещё раз.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null) showToast(context, 'Код подошёл', icon: Ic.check);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.keys,
        builder: (context, _) => _Page(title: 'Код восстановления', children: widget.keys.code == null ? _enter(context) : _show(context, widget.keys.code!)),
      );

  List<Widget> _show(BuildContext context, String code) {
    final p = context.pal, saved = widget.keys.saved;
    return [
      _Card([
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Semantics(
            label: code.split('').join(' '),
            excludeSemantics: true,
            child: Wrap(alignment: WrapAlignment.center, spacing: 18, runSpacing: 8, children: [
              for (final g in RecoveryCode.groups(code))
                Text(g, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: 1.5, color: p.text, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
        ),
      ]),
      const _Note('Код вернёт зашифрованные чаты, если вы потеряете телефон. Запишите его на бумаге или сохраните в менеджере паролей и никому не показывайте.'),
      const _Note('Galinka не знает ваш код и не сможет его восстановить.'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Column(children: [
          if (!saved) ...[
            Pill('Код сохранён', primary: true, onTap: () async {
              await widget.keys.markSaved();
              if (context.mounted) unawaited(Navigator.of(context).maybePop());
            }),
            const SizedBox(height: 8),
          ],
          Pill('Скопировать', onTap: () async {
            await Clipboard.setData(ClipboardData(text: RecoveryCode.groups(code).join(' ')));
            if (context.mounted) showToast(context, 'Скопировано', icon: Ic.copy);
          }),
        ]),
      ),
    ];
  }

  List<Widget> _enter(BuildContext context) {
    final p = context.pal, under = UnderlineInputBorder(borderSide: BorderSide(color: p.line));
    return [
      const _Note('Код показан на устройстве, где вы вошли в Galinka раньше: «Настройки» → «Код восстановления». Или найдите место, куда вы его записали.'),
      Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Код', style: TextStyle(fontSize: 13, color: p.text2)),
          TextField(
            controller: _typed,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            minLines: 1,
            maxLines: 2,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _unlock(),
            style: TextStyle(fontSize: 20, letterSpacing: 1, color: p.text),
            cursorColor: p.text,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
              hintText: '28 букв и цифр',
              hintStyle: TextStyle(letterSpacing: 0, color: p.placeholder),
              errorText: _error,
              errorMaxLines: 3,
              errorStyle: const TextStyle(fontSize: 13, height: 1.35, color: danger),
              enabledBorder: under,
              disabledBorder: under,
              errorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: danger)),
              focusedErrorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: danger)),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.text)),
            ),
          ),
        ]),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Pill(_busy ? 'Проверяем…' : 'Продолжить', primary: true, onTap: _unlock)),
      const _Note('Нет кода под рукой? Обычные чаты работают и без него, ввести код можно позже.'),
    ];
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
    _typed?.cancel();
    _save(); // недопечатанное не теряется, если сразу уйти с экрана
    _name.dispose();
    _login.dispose();
    _about.dispose();
    super.dispose();
  }

  /// Профиль на сервере: правка уходит через секунду после последней буквы.
  final _live = Live.i;
  Timer? _typed;
  String? _refused;

  Future<void> _save() async {
    final live = _live, me = live?.me;
    if (live == null || me == null || _loginError != null) return;
    final fields = {
      if (_name.text.trim().isNotEmpty && _name.text.trim() != me['name']) 'name': _name.text.trim(),
      if (_login.text.trim().isNotEmpty && _login.text.trim().toLowerCase() != me['username']) 'username': _login.text.trim().toLowerCase(),
      if (_about.text.trim() != (me['bio'] ?? s.get<String>('me_about'))) 'bio': _about.text.trim(),
    };
    if (fields.isEmpty) return;
    String? refused;
    try {
      await live.saveMe(fields);
    } on ApiError catch (e) {
      refused = e.message;
    }
    if (mounted) setState(() => _refused = refused);
  }

  bool _photoBusy = false;

  /// Сменить или убрать свою аватарку.
  Future<void> _photo() async {
    final live = _live!;
    final pick = await pickAvatar(context, has: live.me['avatar'] != null);
    if (pick == null || !mounted) return;
    setState(() => _photoBusy = true);
    String? failed;
    try {
      await live.setAvatar(await pick());
    } on ApiError catch (e) {
      failed = e.message;
    } catch (_) {
      failed = 'Это фото не открылось. Выберите другое';
    }
    if (!mounted) return;
    setState(() => _photoBusy = false);
    if (failed != null) showToast(context, failed, icon: Ic.info);
  }

  /// Имя пользователя: латиница, цифры и «_», от 5 до 32 знаков; на сервере — от 3 до 24.
  String? get _loginError {
    final v = _login.text;
    if (v.isEmpty) return null;
    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(v)) return 'Только латинские буквы, цифры и «_»';
    final min = _live == null ? 5 : 3;
    if (v.length < min) return 'Не короче $min знаков';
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
                if (_live != null) {
                  _typed?.cancel();
                  _typed = Timer(const Duration(seconds: 1), _save);
                } else if (key != 'me_login' || _loginError == null) {
                  s.set(key, v.trim());
                }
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
      Center(
        child: Semantics(
          button: _live != null,
          label: _live == null ? null : 'Сменить фото',
          child: GestureDetector(
            onTap: _live == null || _photoBusy ? null : _photo,
            child: Stack(clipBehavior: Clip.none, children: [
              Hero(tag: 'me-avatar', child: _MeAvatar(_name.text, size: 96)),
              if (_live != null)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p.text, shape: BoxShape.circle, border: Border.all(color: p.bg, width: 3)),
                    child: _photoBusy
                        ? SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.bg))
                        : Icon24(Ic.pen, size: 16, color: p.bg),
                  ),
                ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _Card([
        field('Имя', _name, 'me_name', hint: 'Как вас зовут', max: _live == null ? 64 : 40),
        field('Имя пользователя', _login, 'me_login', prefix: '@', hint: 'login', error: _loginError ?? _refused, max: _live == null ? 32 : 24),
        field('О себе', _about, 'me_about', hint: 'Пара слов о себе', maxLines: 3, max: 140),
      ]),
      const _Note('По имени пользователя вас смогут найти и написать, не зная телефона.'),
      if (_live == null) const _ServerNote(),
      // Удалять аккаунт сервер пока не умеет — кнопка появится вместе с этим.
      if (_live == null) _Card([
        _Nav(Ic.trash, 'Удалить аккаунт', red: true, onTap: () => confirm(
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
  const _Page({required this.title, required this.children, this.top, this.tab = false});

  final String title;
  final bool tab;
  final List<Widget> children;

  /// Закреплено под заголовком и не прокручивается: превью в «Оформлении».
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // В разделе меню заголовок как у «Чатов» и «Контактов», на вложенном экране — с «Назад».
          tab
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                  child: SizedBox(
                    height: 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(title, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -.6, color: p.text)),
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                  child: Row(children: [
                    TapIcon(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
                    Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text))),
                  ]),
                ),
          ?top,
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(top: 4, bottom: tab ? 110 : 32 + MediaQuery.paddingOf(context).bottom),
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

/// Иконка раздела: просто линия цвета второстепенного текста, без плашки; «Выйти» — красная.
class _Badge extends StatelessWidget {
  const _Badge(this.icon, {this.red = false});

  final String icon;
  final bool red;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(dimension: 28, child: Center(child: Icon24(icon, size: 22, color: red ? danger : context.pal.text2)));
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

  // Слушает настройку сам: строка перерисовывается сразу, даже если экран вокруг не перестраивается.
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Prefs.i, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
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
  Widget build(BuildContext context) => ListenableBuilder(listenable: Prefs.i, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final s = Prefs.i, now = s.get<T>(pref);
    return _Line(label, value: options[now] ?? '', onTap: () async {
      final picked = await choose<T>(context, label, [for (final MapEntry(:key, :value) in options.entries) (key, value)], now: now);
      if (picked != null && picked != now) s.set(pref, picked);
    });
  }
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
