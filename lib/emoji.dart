import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'theme.dart';
import 'widgets.dart';

const _sets = <(String, String, List<String>)>[
  ('Смайлы', '😀', ['😀', '😃', '😄', '😁', '😆', '🥹', '😅', '😂', '🤣', '🥲', '☺️', '😊', '😇', '🙂', '🙃', '😉', '😌', '😍', '🥰', '😘', '😗', '😋', '😛', '😜', '🤪', '🤨', '🧐', '🤓', '😎', '🥸', '🤩', '🥳', '😏', '😒', '😞', '😔', '😟', '😕', '🙁', '😣', '😖', '😫', '😩', '🥺', '😢', '😭', '😤', '😠', '😡', '🤯', '😳', '🥵', '🥶', '😱', '😨', '😰', '🤔', '🫡', '🤭', '🫢', '🤫', '😶', '😐', '😬', '🙄', '😴', '🤤', '😪', '😵', '🤐', '🥴', '🤢', '🤮', '🤧', '😷']),
  ('Жесты', '👍', ['👍', '👎', '👌', '🤌', '✌️', '🤞', '🫰', '🤟', '🤘', '🤙', '👈', '👉', '👆', '👇', '☝️', '✋', '🤚', '🖐', '🖖', '👋', '🤝', '🙏', '👏', '🙌', '🫶', '👐', '🤲', '💪', '🦾', '✍️', '🤳', '💅', '👀', '🧠', '🫀', '👄']),
  ('Сердца', '❤️', ['❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '❤️‍🔥', '❤️‍🩹', '💔', '💕', '💞', '💓', '💗', '💖', '💘', '💝', '💟', '♥️', '💌', '💋', '🌹', '✨', '⭐️', '🌟', '💫', '🔥', '💥', '🎉', '🎊']),
  ('Природа', '🌿', ['🌿', '🍃', '🍂', '🍁', '🌸', '🌼', '🌻', '🌷', '🌹', '🥀', '🌲', '🌳', '🌴', '🌵', '🍄', '🌾', '🌙', '☀️', '⛅️', '🌧', '⛈', '❄️', '🌈', '🌊', '🐶', '🐱', '🦊', '🐻', '🐼', '🐨', '🐯', '🦁', '🐸', '🐵', '🐧', '🐦', '🦉', '🐝', '🦋', '🐞']),
  ('Еда', '🍒', ['🍒', '🍓', '🫐', '🍇', '🍉', '🍊', '🍋', '🍌', '🍍', '🥭', '🍎', '🍐', '🍑', '🥝', '🥑', '🍅', '🥕', '🌽', '🥔', '🍞', '🥐', '🧀', '🍳', '🥞', '🍔', '🍟', '🍕', '🌭', '🥪', '🌮', '🍜', '🍣', '🍰', '🎂', '🍫', '🍩', '🍪', '☕️', '🍵', '🍷']),
  ('Разное', '⚽️', ['⚽️', '🏀', '🎸', '🎧', '🎮', '🎲', '🎯', '🏆', '🚗', '🚲', '✈️', '🚀', '🏠', '🏕', '⛺️', '🗺', '📷', '📱', '💻', '⌚️', '💡', '📚', '✏️', '📌', '📎', '🔑', '🎁', '🎈', '💰', '⏰', '✅', '❌']),
];

/// Панель эмодзи вместо клавиатуры: вкладки разделов сверху, недавние первыми, стереть — справа.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({super.key, required this.recent, required this.onPick, this.onBackspace});

  final List<String> recent;
  final ValueChanged<String> onPick;

  /// Без него кнопки «Стереть» нет: панель выбирает реакцию, а не набирает текст.
  final VoidCallback? onBackspace;

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  late int _tab = widget.recent.isEmpty ? 1 : 0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final tabs = [('Недавние', '🕘', widget.recent), ..._sets];
    return SizedBox(
      height: 280,
      child: Column(children: [
        SizedBox(
          height: 44,
          child: Row(children: [
            Expanded(
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                for (var i = 0; i < tabs.length; i++)
                  if (i > 0 || widget.recent.isNotEmpty)
                    Semantics(
                      button: true,
                      selected: i == _tab,
                      label: tabs[i].$1,
                      child: GestureDetector(
                        onTap: () => setState(() => _tab = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Motion.screen,
                          width: 40,
                          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: i == _tab ? p.line : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                          child: Text(tabs[i].$2, style: const TextStyle(fontSize: 20)),
                        ),
                      ),
                    ),
              ]),
            ),
            if (widget.onBackspace != null) TapIcon(tooltip: 'Стереть', onPressed: widget.onBackspace, icon: Icon24(Ic.backspace, color: p.text2)),
          ]),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: GridView.builder(
              key: ValueKey(_tab),
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 46),
              itemCount: tabs[_tab].$3.length,
              itemBuilder: (_, i) {
                final e = tabs[_tab].$3[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => widget.onPick(e),
                  child: Center(child: Text(e, style: const TextStyle(fontSize: 28))),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}
