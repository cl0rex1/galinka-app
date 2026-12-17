import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'attach.dart';
import 'contacts.dart';
import 'conversation.dart';
import 'home.dart';
import 'empty.dart';
import 'icons.dart';
import 'prefs.dart';
import 'theme.dart';
import 'viewer.dart';
import 'voice.dart';
import 'widgets.dart';

/// Имя собеседника, которое перелетает между шапкой чата и профилем: кегль плавно меняется в полёте,
/// а не растягивается картинкой.
class NameHero extends StatelessWidget {
  const NameHero(this.name, {super.key, required this.style, this.align = TextAlign.center});

  final String name;
  final TextStyle style;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => Hero(
        tag: 'name-$name',
        flightShuttleBuilder: (_, a, d, from, to) {
          final f = ((from.widget as Hero).child as Text).style!, t = ((to.widget as Hero).child as Text).style!;
          return AnimatedBuilder(
            animation: a,
            builder: (_, _) => Material(
              type: MaterialType.transparency,
              child: Center(
                child: Text(name, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: TextStyle.lerp(f, t, Motion.screen.transform(a.value))),
              ),
            ),
          );
        },
        child: Text(name, textAlign: align, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      );
}

/// Профиль собеседника или группы: аватар перелетает из шапки чата, ниже — действия, сведения и вложения из переписки.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.chat, required this.messages});

  final ChatPreview chat;
  final List<Msg> messages;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late bool _muted = widget.chat.muted;
  int _tab = 0;

  /// Прокрутка ведёт шапку: аватар уменьшается и гаснет, имя переезжает в верхнюю строку.
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Один и тот же список между перестройками: по нему снимок находит свою миниатюру при закрытии просмотра.
  late final _photos = [for (final m in widget.messages) ...?m.photos];

  @override
  Widget build(BuildContext context) {
    final p = context.pal, c = widget.chat;
    final photos = _photos;
    final files = [for (final m in widget.messages) if (m.file != null) m];
    final voices = [for (final m in widget.messages) if (m.wave != null) m];
    final members = demoContacts.take((c.members - 1).clamp(0, 5)).toList();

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

    final media = switch (_tab) {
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
              for (final m in files) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: Align(alignment: Alignment.centerLeft, child: FileBody(m.file!, out: false))),
            ]),
      _ => voices.isEmpty
          ? empty(Figure.voice, 'Пока нет голосовых')
          : Column(children: [
              for (final m in voices)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Align(alignment: Alignment.centerLeft, child: VoiceBody(wave: m.wave!, seconds: m.seconds, audio: m.audio, out: false)),
                ),
            ]),
    };

    // Доля, на которую шапка ушла вверх: 0 — всё на месте, 1 — имя уже под верхней строкой.
    double gone() => _scroll.hasClients ? (_scroll.offset / 150).clamp(0.0, 1.0) : 0;

    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
        ListView(controller: _scroll, padding: const EdgeInsets.only(top: 48, bottom: 32), children: [
          Center(
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (_, child) {
                final t = gone();
                return Opacity(
                  opacity: (1 - t * 1.4).clamp(0.0, 1.0),
                  child: Transform.scale(scale: 1 - .35 * t, alignment: Alignment.bottomCenter, child: child),
                );
              },
              child: Hero(
                tag: 'avatar-${c.name}',
                // Material — чтобы буквы в полёте не теряли стиль текста (жёлтое подчёркивание Flutter).
                child: Material(type: MaterialType.transparency, child: Avatar(c.initials, size: 104, online: c.online, plus: c.plus, icon: c.saved ? Ic.bookmark : null)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          NameHero(c.name, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: -.4, color: p.text)),
          const SizedBox(height: 4),
          Text(
            c.saved ? 'заметки для себя' : c.group ? participants(c.members) : c.online ? 'в сети' : 'был(а) недавно',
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
              }, on: _muted),
              // Поиск идёт в переписке: профиль закрывается и отдаёт ей команду.
              action(Ic.search, 'Поиск', () => Navigator.of(context).pop('search')),
            ]),
          ),
          if (c.group)
            card([
              info('описание', 'Встречи, поездки и всё, что обсуждаем вместе'),
              Divider(height: 1, color: p.line),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text('Участники', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
              ),
              for (final m in members)
                ContactRow(m, onCard: true, onTap: () => Navigator.of(context).push(slideRoute(ConversationScreen(chat: m.chat)))),
              if (c.members - 1 > members.length)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Text('и ещё ${c.members - 1 - members.length}', style: TextStyle(fontSize: 14, color: p.text2)),
                ),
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
            child: Segmented(labels: const ['Фото', 'Файлы', 'Голосовые'], index: _tab, onChanged: (i, _) => setState(() => _tab = i)),
          ),
          const SizedBox(height: 12),
          // Вкладка меняется сразу, как разделы в нижнем меню: едет только бегунок переключателя.
          KeyedSubtree(key: ValueKey(_tab), child: media),
        ]),
        // Верхняя строка: «Назад» всегда, имя проявляется, когда большое ушло под неё.
        AnimatedBuilder(
          animation: _scroll,
          builder: (_, _) {
            final t = gone(), on = ((t - .7) / .3).clamp(0.0, 1.0);
            return Container(
              height: 48,
              decoration: BoxDecoration(
                color: p.bg.withValues(alpha: on),
                border: Border(bottom: BorderSide(color: p.line.withValues(alpha: on), width: .5)),
              ),
              child: Row(children: [
                TapIcon(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
                Expanded(
                  child: Opacity(
                    opacity: on,
                    child: Transform.translate(
                      offset: Offset(0, 8 * (1 - on)),
                      child: Text(c.name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text)),
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ]),
            );
          },
        ),
        ]),
      ),
    );
  }
}
