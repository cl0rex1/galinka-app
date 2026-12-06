import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import 'appearance.dart';
import 'widgets.dart';

/// Доступа к микрофону нет: шторка показывает, какой тумблер включить, и ведёт прямо в настройки Galinka.
Future<void> showMicAccess(BuildContext context) {
  final p = context.pal;
  return showModalBottomSheet(
    context: context,
    backgroundColor: p.surface,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const _ToggleHint(),
          const SizedBox(height: 22),
          Text('Включите микрофон', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.3, color: p.text)),
          const SizedBox(height: 6),
          Text(
            'В настройках Galinka переключите «Микрофон». Без него голосовые не записать.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.35, color: p.text2),
          ),
          const SizedBox(height: 22),
          Pill('Открыть настройки', primary: true, onTap: () {
            Navigator.of(sheet).pop();
            PhotoManager.openSetting();
          }),
          const SizedBox(height: 4),
          QuietButton('Не сейчас', onTap: () => Navigator.of(sheet).pop()),
        ]),
      ),
    ),
  );
}

/// Запись настоящих Настроек iOS: тумблер включается, держится, выключается — по кругу.
/// Тумблер из видео узнаётся с первого взгляда, нарисованный — нет. С «Уменьшить движение» — один кадр «включено».
class _ToggleHint extends StatelessWidget {
  const _ToggleHint();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Подсказка: включите тумблер «Микрофон»',
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.asset(
            MediaQuery.disableAnimationsOf(context) ? 'assets/hints/mic-toggle-on.png' : 'assets/hints/mic-toggle.webp',
            width: double.infinity,
            fit: BoxFit.fitWidth,
            gaplessPlayback: true,
          ),
        ),
      );
}
