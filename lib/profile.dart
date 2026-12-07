import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'attach.dart';
import 'contacts.dart';
import 'conversation.dart';
import 'home.dart';
import 'icons.dart';
import 'theme.dart';
import 'viewer.dart';
import 'voice.dart';
import 'widgets.dart';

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
                duration: const Duration(milliseconds: 240),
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
                          duration: const Duration(milliseconds: 280),
                          switchInCurve: Motion.pop,
                          transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
                          child: Icon24(icon, key: ValueKey(icon), size: 22, color: on ? p.acc : p.text),
                        ),
                        const SizedBox(height: 4),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 240),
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

    Widget empty(String s) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(child: Text(s, style: TextStyle(fontSize: 14, color: p.text2))),
        );

    final media = switch (_tab) {
      0 => photos.isEmpty
          ? empty('Пока нет фото')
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
          ? empty('Пока нет файлов')
          : Column(children: [
              for (final m in files) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: Align(alignment: Alignment.centerLeft, child: FileBody(m.file!, out: false))),
            ]),
      _ => voices.isEmpty
          ? empty('Пока нет голосовых')
          : Column(children: [
              for (final m in voices)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Align(alignment: Alignment.centerLeft, child: VoiceBody(wave: m.wave!, seconds: m.seconds, audio: m.audio, out: false)),
                ),
            ]),
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Row(children: [
            TapIcon(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
          ]),
          Center(
            child: Hero(
              tag: 'avatar-${c.name}',
              child: Avatar(c.initials, size: 104, online: c.online, plus: c.plus, icon: c.saved ? Ic.bookmark : null),
            ),
          ),
          const SizedBox(height: 14),
          Text(c.name, textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.4, color: p.text)),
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
                HapticFeedback.selectionClick();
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
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Motion.screen,
            child: KeyedSubtree(key: ValueKey(_tab), child: media),
          ),
        ]),
      ),
    );
  }
}
