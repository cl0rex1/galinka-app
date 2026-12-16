import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import 'appearance.dart';
import 'empty.dart';
import 'icons.dart';
import 'widgets.dart';

/// Доступа к микрофону нет: шторка показывает, какой тумблер включить, и ведёт прямо в настройки Galinka.
Future<void> showMicAccess(BuildContext context) {
  final p = context.pal;
  // На Android в настройках не тумблер, а «Разрешения» → «Микрофон» с выбором из списка.
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  return showGlassSheet(context, handle: true, builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (android) ...[const Hairline(Figure.mic, size: 88), const SizedBox(height: 16)] else ...[const _ToggleHint(), const SizedBox(height: 22)],
          Text('Включите микрофон', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -.3, color: p.text)),
          const SizedBox(height: 6),
          Text(
            android
                ? 'В настройках Galinka откройте «Разрешения» → «Микрофон» и разрешите доступ. Без него голосовые не записать.'
                : 'В настройках Galinka переключите «Микрофон». Без него голосовые не записать.',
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

/// Строка как в Настройках: иконка, «Микрофон» и тумблер, который сам включается и выключается.
/// На iOS тумблер — настоящий системный UISwitch (AppDelegate.swift), он и выглядит, и движется как в Настройках;
/// в вебе — обычный Switch в зелёном. С «Уменьшить движение» просто включён.
class _ToggleHint extends StatefulWidget {
  const _ToggleHint();

  @override
  State<_ToggleHint> createState() => _ToggleHintState();
}

class _ToggleHintState extends State<_ToggleHint> {
  static final _native = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  Timer? _timer;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    // Тот же ритм, что у нативного: цикл 3 с, включён дольше.
    if (!_native) _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => setState(() => _tick = (_tick + 1) % 15));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Подсказка: включите тумблер «Микрофон»',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.acc.withValues(alpha: .14), borderRadius: BorderRadius.circular(8)),
            child: Icon24(Ic.mic, size: 20, color: p.acc),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text('Микрофон', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: p.text))),
          SizedBox(
            width: 64,
            height: 40,
            child: _native
                ? UiKitView(
                    viewType: 'galinka/hint-switch',
                    creationParams: {'still': still},
                    creationParamsCodec: const StandardMessageCodec(),
                  )
                : IgnorePointer(
                    child: Switch(
                      value: still || (_tick >= 4 && _tick < 13),
                      onChanged: (_) {},
                      activeTrackColor: const Color(0xFF34C759), // зелёный тумблера iOS
                      activeThumbColor: Colors.white,
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}
