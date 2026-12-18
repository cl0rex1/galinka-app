import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'attach.dart';
import 'contacts.dart';
import 'conversation.dart';
import 'home.dart';
import 'hotbar.dart';
import 'empty.dart';
import 'icons.dart';
import 'live.dart';
import 'prefs.dart';
import 'theme.dart';
import 'viewer.dart';
import 'voice.dart';
import 'widgets.dart';

/// Профиль собеседника или группы: аватар перелетает из шапки чата, ниже — действия, сведения и вложения из переписки.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.chat, required this.messages});

  final ChatPreview chat;
  final List<Msg> messages;

  // Раскладка верха: отступ списка, аватар, промежуток и строка имени. По ним имя знает,
  // откуда уезжает в верхнюю строку.
  static const _top = 60.0, _avatar = 112.0, _gap = 14.0, _nameH = 30.0;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late bool _muted = widget.chat.muted;
  int _tab = 0;

  /// Участники группы с сервера; у демо — из контактов.
  List<Contact>? _members;

  @override
  void initState() {
    super.initState();
    _open(0);
    final live = Live.i, c = widget.chat;
    if (live != null && c.group && c.id != null) {
      live.members(c.id!).then((m) => mounted ? setState(() => _members = m) : null, onError: (_) {});
    }
  }

  /// Прокрутка ведёт шапку: аватар уменьшается и гаснет, имя переезжает в верхнюю строку.
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Один и тот же список между перестройками: по нему снимок находит свою миниатюру при закрытии просмотра.
  late List<Object> _photos = [for (final m in widget.messages) ...?m.photos];

  /// Вложения с сервера по вкладкам; null — ещё грузятся. У демо — из переписки.
  late final _live = widget.chat.id == null ? null : Live.i;
  final _media = <int, List<Msg>>{};

  Future<void> _open(int tab) async {
    final live = _live;
    if (live == null || _media.containsKey(tab)) return;
    final got = await live.attachments(widget.chat.id!, const ['media', 'file', 'voice'][tab]).catchError((_) => const <Msg>[]);
    if (!mounted) return;
    setState(() {
      _media[tab] = got;
      if (tab == 0) _photos = [for (final m in got) ...?m.photos];
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, c = widget.chat;
    final photos = _photos;
    List<Msg> of(int tab) => _live == null ? widget.messages : _media[tab] ?? const [];
    final files = [for (final m in of(1)) if (m.file != null) m];
    final voices = [for (final m in of(2)) if (m.wave != null) m];
    final live = c.id != null || c.person != null;
    final members = live ? _members ?? const <Contact>[] : demoContacts.take((c.members - 1).clamp(0, 5)).toList();

    // Кнопка проседает под пальцем; у переключателя цвет перетекает, а иконка сменяется с пружинкой.
    Widget action(String icon, String label, VoidCallback onTap, {bool on = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Press(
              child: AnimatedContainer(
                duration: Motion.short,
                curve: Motion.screen,
                decoration: BoxDecoration(color: on ? p.acc.withValues(alpha: .16) : p.bubbleIn, borderRadius: BorderRadius.circular(16)),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    splashFactory: NoSplash.splashFactory,
                    onTap: onTap,
                    child: SizedBox(
                      height: 64,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        AnimatedSwitcher(
                          duration: Motion.medium,
                          switchInCurve: Motion.pop,
                          transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
                          child: Icon24(icon, key: ValueKey(icon), size: 22, color: on ? p.acc : p.text),
                        ),
                        const SizedBox(height: 4),
                        AnimatedDefaultTextStyle(
                          duration: Motion.short,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: on ? p.acc : p.text),
                          child: Text(label),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    Widget card(List<Widget> children) => Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        );

    Widget info(String label, String value) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TextStyle(fontSize: 15, color: p.text)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 13, color: p.text2)),
          ]),
        );

    Widget empty(Figure f, String s) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Center(child: EmptyState(f, s, size: 72)),
        );

    final media = _live != null && !_media.containsKey(_tab)
        ? const SizedBox(height: 160)
        : switch (_tab) {
      0 => photos.isEmpty
          ? empty(Figure.photo, 'Пока нет фото')
          : GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [for (var i = 0; i < photos.length; i++) PhotoTile(photos, i, radius: 6)],
            ),
      1 => files.isEmpty
          ? empty(Figure.file, 'Пока нет файлов')
          : Column(children: [
              for (final m in files) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: Align(alignment: Alignment.centerLeft, child: FileBody(m.file!, remote: m.remote, out: false))),
            ]),
      _ => voices.isEmpty
          ? empty(Figure.voice, 'Пока нет голосовых')
          : Column(children: [
              for (final m in voices)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Align(alignment: Alignment.centerLeft, child: VoiceBody(wave: m.wave!, seconds: m.seconds, audio: m.audio, remote: m.remote?.id, out: false)),
                ),
            ]),
    };

    // Доля, на которую шапка ушла вверх: 0 — всё на месте, 1 — имя уже под верхней строкой.
    double gone() => _scroll.hasClients ? (_scroll.offset / 150).clamp(0.0, 1.0) : 0;

    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
        // Пружинит у краёв: потянуть вниз — аватар подрастает, как в Telegram.
        ListView(controller: _scroll, physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()), padding: const EdgeInsets.only(top: ProfileScreen._top, bottom: 32), children: [
          Center(
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (_, child) {
                final t = gone(), pull = _scroll.hasClients ? (-_scroll.offset).clamp(0.0, 200.0) : 0.0;
                return Opacity(
                  opacity: (1 - t * 1.4).clamp(0.0, 1.0),
                  child: Transform.scale(scale: 1 - .35 * t + pull / 260, alignment: Alignment.bottomCenter, child: child),
                );
              },
              child: Hero(
                tag: 'avatar-${c.name}',
                // В полёте аватар рисуется под текущий размер: буквы растут вместе с кругом,
                // а точка «в сети» и обводка, которых нет в шапке чата, проявляются плавно.
                flightShuttleBuilder: (_, flight, _, _, _) => Material(
                  type: MaterialType.transparency,
                  child: LayoutBuilder(builder: (_, box) {
                    final icon = c.saved ? Ic.bookmark : null;
                    return Stack(children: [
                      Avatar(c.initials, photo: c.avatar, size: box.maxWidth, icon: icon),
                      FadeTransition(opacity: flight, child: Avatar(c.initials, photo: c.avatar, size: box.maxWidth, online: c.online, plus: c.plus, icon: icon)),
                    ]);
                  }),
                ),
                // Material — чтобы буквы в полёте не теряли стиль текста (жёлтое подчёркивание Flutter).
                child: Material(type: MaterialType.transparency, child: Avatar(c.initials, photo: c.avatar, size: ProfileScreen._avatar, online: c.online, plus: c.plus, icon: c.saved ? Ic.bookmark : null)),
              ),
            ),
          ),
          const SizedBox(height: ProfileScreen._gap),
          // Само имя лежит поверх списка и уезжает в верхнюю строку; здесь только его место.
          const SizedBox(height: ProfileScreen._nameH),
          const SizedBox(height: 4),
          Text(
            c.saved ? 'заметки для себя' : c.group ? participants(c.members) : c.online ? 'в сети' : c.person?.seen ?? 'был(а) недавно',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: !c.group && c.online ? p.acc : p.text2),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              action(Ic.chats, 'Чат', () => Navigator.of(context).maybePop()),
              action(_muted ? Ic.mute : Ic.sound, _muted ? 'Без звука' : 'Звук', () {
                Haptic.selectionClick();
                setState(() => _muted = !_muted);
                if (c.id != null) Live.i?.prefs(c, muted: _muted).catchError((_) => mounted ? setState(() => _muted = !_muted) : null);
              }, on: _muted),
              // Поиск идёт в переписке: профиль закрывается и отдаёт ей команду.
              action(Ic.search, 'Поиск', () => Navigator.of(context).pop('search')),
            ]),
          ),
          if (c.group)
            card([
              if (!live) ...[
                info('описание', 'Встречи, поездки и всё, что обсуждаем вместе'),
                Divider(height: 1, color: p.line),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text('Участники', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
              ),
              for (final m in members)
                ContactRow(m, onCard: true, onTap: () => openChat(context, m.chat)),
              if (c.members - 1 > members.length && (!live || _members != null))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Text('и ещё ${c.members - 1 - members.length}', style: TextStyle(fontSize: 14, color: p.text2)),
                ),
            ])
          else if (c.person case final who?)
            card([
              if (who.username case final login?) info('имя пользователя', '@$login'),
              if (who.username != null && who.bio.isNotEmpty) Divider(height: 1, color: p.line),
              if (who.bio.isNotEmpty) info('о себе', who.bio),
            ])
          else if (!c.saved)
            card([
              info('имя пользователя', '@${c.name.split(' ').first.toLowerCase()}'),
              Divider(height: 1, color: p.line),
              info('о себе', 'Люблю закаты и калину'),
            ]),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Segmented(labels: const ['Фото', 'Файлы', 'Голосовые'], index: _tab, onChanged: (i, _) {
              setState(() => _tab = i);
              _open(i);
            }),
          ),
          const SizedBox(height: 12),
          // Вкладка меняется сразу, как разделы в нижнем меню: едет только бегунок переключателя.
          KeyedSubtree(key: ValueKey(_tab), child: media),
        ]),
        // Верхняя строка: «Назад» всегда, имя проявляется, когда большое ушло под неё.
        AnimatedBuilder(
          animation: _scroll,
          builder: (_, _) {
            // Подложка строки набирается к моменту, когда имя в неё приезжает (прокрутка на 185).
            final on = _scroll.hasClients ? ((_scroll.offset - 130) / 55).clamp(0.0, 1.0) : 0.0;
            return Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: p.bg.withValues(alpha: on),
                border: Border(bottom: BorderSide(color: p.line.withValues(alpha: on), width: .5)),
              ),
              child: Row(children: [
                // То же стеклянное «Назад», что в шапке чата: кнопка не переезжает при переходе.
                BarShell(radius: 24, child: TapIcon(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text))),
                const Spacer(),
              ]),
            );
          },
        ),
        // Имя едет вместе со списком, а дойдя до верхней строки, останавливается в ней и
        // уменьшается до её размера — одно и то же имя, а не два, сменяющих друг друга.
        AnimatedBuilder(
          animation: _scroll,
          builder: (_, _) {
            const top = ProfileScreen._top + ProfileScreen._avatar + ProfileScreen._gap, h = ProfileScreen._nameH;
            final off = _scroll.hasClients ? _scroll.offset : 0.0;
            final y = math.max(top - off, (60 - h) / 2), t = ((top - y) / (top - (60 - h) / 2)).clamp(0.0, 1.0);
            return Positioned(
              left: 16 + 48 * t,
              right: 16 + 48 * t,
              top: y,
              height: h,
              child: IgnorePointer(
                child: Center(
                  child: Text(c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 24 - 8 * t, fontWeight: FontWeight.w600, letterSpacing: -.4 * (1 - t), color: p.text)),
                ),
              ),
            );
          },
        ),
        ]),
      ),
    );
  }
}
