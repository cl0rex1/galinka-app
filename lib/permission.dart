import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import 'appearance.dart';
import 'icons.dart';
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
          const _ToggleHint(label: 'Микрофон', icon: Ic.mic),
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

/// Строка как в Настройках iOS: палец нажимает, тумблер включается, пауза — и по кругу.
class _ToggleHint extends StatefulWidget {
  const _ToggleHint({required this.label, required this.icon});

  final String label, icon;

  @override
  State<_ToggleHint> createState() => _ToggleHintState();
}

class _ToggleHintState extends State<_ToggleHint> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Доля пути от a до b на общей шкале цикла.
  static double _seg(double t, double a, double b, [Curve c = Curves.easeInOut]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  // Зелёный — как у настоящего тумблера iOS: человек ищет на экране именно его.
  static const _green = Color(0xFF34C759);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Подсказка: включите тумблер «${widget.label}»',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final t = still ? .8 : _c.value;
          final finger = _seg(t, .12, .32) * (1 - _seg(t, .62, .74)); // подлетает и уходит
          final press = _seg(t, .32, .4) * (1 - _seg(t, .4, .5)); // нажатие
          final on = _seg(t, .38, .56, Curves.easeOutBack) * (1 - _seg(t, .9, 1)); // включился, в конце тихо сбросился
          return Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.acc.withValues(alpha: .14), borderRadius: BorderRadius.circular(8)),
                child: Icon24(widget.icon, size: 20, color: p.acc),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(widget.label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: p.text))),
              SizedBox(
                width: 51,
                height: 31,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color.lerp(p.line2, _green, on.clamp(0.0, 1.0)),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 2 + 20 * on,
                    top: 2,
                    child: Container(
                      width: 27,
                      height: 27,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 4, offset: const Offset(0, 2))],
                      ),
                    ),
                  ),
                  // Палец: полупрозрачный круг, при нажатии чуть сжимается.
                  Positioned(
                    left: -1.5, // по центру бегунка
                    top: -1.5 + 22 * (1 - finger),
                    child: Opacity(
                      opacity: finger,
                      child: Transform.scale(
                        scale: 1 - .18 * press,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: p.text.withValues(alpha: .28),
                            shape: BoxShape.circle,
                            border: Border.all(color: p.text.withValues(alpha: .5), width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}
