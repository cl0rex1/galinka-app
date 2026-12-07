import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'home.dart';
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// Гайд после регистрации. Второй шаг — «Сделайте своей»: тема и цвет с живым превью.
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  static const _count = 4;
  final _pages = PageController();
  int _i = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) => _pages.animateToPage(i, duration: const Duration(milliseconds: 550), curve: Motion.screen);
  void _next() => _i < _count - 1 ? _go(_i + 1) : Navigator.of(context).pushAndRemoveUntil(riseRoute(const HomeScreen()), (_) => false);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (var i = 0; i < _count; i++)
                    Expanded(
                      child: Container(
                        height: 2,
                        margin: EdgeInsets.only(right: i < _count - 1 ? 6 : 0),
                        decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(1)),
                        alignment: Alignment.centerLeft,
                        child: AnimatedFractionallySizedBox(
                          widthFactor: i <= _i ? 1 : 0,
                          heightFactor: 1, // иначе полоска без высоты и не видна
                          duration: const Duration(milliseconds: 450),
                          curve: Motion.screen,
                          child: ColoredBox(color: p.acc),
                        ),
                      ),
                    ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: QuietButton('Пропустить', onTap: () => _go(_count - 1)),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _i = i),
                  children: [
                    _IconSlide(GuideIcons.chats, 'Чаты и группы', 'Переписки, фото, голосовые и файлы с теми, кто вам дорог.', active: _i == 0),
                    const AppearancePicker(title: 'Сделайте своей', subtitle: 'Тему и цвет можно сменить потом в настройках.'),
                    _IconSlide(GuideIcons.desktop, 'Galinka на компьютере', 'Откройте сайт или приложение и отсканируйте QR-код телефоном.', active: _i == 2),
                    _IconSlide(GuideIcons.search, 'Поиск', 'Находите чаты и старые сообщения по одному слову.', active: _i == 3),
                  ],
                ),
              ),
              Pill(_i == _count - 1 ? 'Начать' : 'Далее', primary: true, onTap: _next),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconSlide extends StatelessWidget {
  const _IconSlide(this.icon, this.title, this.text, {required this.active});

  final Path Function() icon;
  final String title, text;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Иконка рисуется линией, когда слайд становится текущим.
        TweenAnimationBuilder<double>(
          key: ValueKey(active),
          tween: Tween(begin: active ? 0 : 1, end: 1),
          duration: const Duration(milliseconds: 1200),
          curve: Motion.screen,
          builder: (_, v, _) => SizedBox.square(dimension: 112, child: CustomPaint(painter: LineIcon(icon(), p.text, v))),
        ),
        const SizedBox(height: 40),
        Text(
          title,
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -.6, color: p.text),
        ),
        const SizedBox(height: 10),
        Text(text, style: TextStyle(fontSize: 17, color: p.text2, height: 1.4)),
      ],
    );
  }
}

/// Тема и цвет с живым превью переписки: шаг гайда и раздел «Оформление» в настройках.
class AppearancePicker extends StatelessWidget {
  const AppearancePicker({super.key, this.title, this.subtitle, this.center = true});

  final String? title, subtitle;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, a = context.appearance, platform = MediaQuery.platformBrightnessOf(context);
    return Column(
      mainAxisAlignment: center ? MainAxisAlignment.center : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -.6, color: p.text),
          ),
          const SizedBox(height: 10),
        ],
        if (subtitle != null) ...[Text(subtitle!, style: TextStyle(fontSize: 17, color: p.text2, height: 1.4)), const SizedBox(height: 22)],
        const _Preview(),
        const SizedBox(height: 20),
        Segmented(
          labels: const ['Тёмная', 'Светлая', 'Как в системе'],
          index: a.theme.index,
          onChanged: (i, tap) => a.setTheme(ThemeChoice.values[i], from: tap, platform: platform),
        ),
        const SizedBox(height: 18),
        const _Swatches(),
        const SizedBox(height: 14),
        Text(
          a.accent.name,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text),
        ),
      ],
    );
  }
}

/// Кусочек переписки в выбранной теме и цвете.
class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    // Углы и текст как в переписке: превью в «Оформлении» сразу показывает выбор.
    final r = Prefs.i.bubbleRadius * .8, small = r < 5 ? r : 5.0;
    Widget bubble(String text, {bool out = false, bool joined = false}) => Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: out ? p.acc : p.bubbleIn,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(r),
            topRight: Radius.circular(out && joined ? small : r),
            bottomLeft: Radius.circular(out ? r : small),
            bottomRight: Radius.circular(out ? small : r),
          ),
        ),
        child: Text(text, style: TextStyle(fontSize: Prefs.i.textSize - 1, color: out ? p.onAcc : p.text)),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.bubbleIn, shape: BoxShape.circle),
                child: Text(
                  'Д',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Денис',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text, height: 1.2),
                  ),
                  Text('в сети', style: TextStyle(fontSize: 12, color: p.acc)),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Divider(height: 1, thickness: 1, color: p.line),
          ),
          const SizedBox(height: 8),
          bubble('Кто в субботу на дачу?'),
          bubble('Я за!', out: true),
          bubble('Возьму гитару', out: true, joined: true),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(color: p.bubbleIn, borderRadius: BorderRadius.circular(16)),
                  child: Text('Сообщение', style: TextStyle(fontSize: 13, color: p.text2)),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Swatches extends StatelessWidget {
  const _Swatches();

  @override
  Widget build(BuildContext context) {
    final p = context.pal, a = context.appearance, current = a.accent.id;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final accent in Accent.all)
          _Swatch(
            label: accent.name,
            selected: current == accent.id,
            onTap: () => a.setAccent(accent),
            fill: accent.id == 'mono'
                ? BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(colors: [p.text, p.text, p.bg, p.bg], stops: const [0, .5, .5, 1]),
                    border: Border.all(color: p.line2),
                  )
                : BoxDecoration(shape: BoxShape.circle, color: accent.forBrightness(p.brightness)),
          ),
        _Swatch(
          label: 'Свой цвет',
          selected: current == 'custom',
          onTap: () => _pickCustom(context),
          fill: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
              colors: [Color(0xFFFF6B6B), Color(0xFFFFC266), Color(0xFF62D9A8), Color(0xFF8CC8FF), Color(0xFFB9A2FF), Color(0xFFFF8FC4), Color(0xFFFF6B6B)],
            ),
          ),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.label, required this.selected, required this.onTap, required this.fill});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final BoxDecoration fill;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        focusColor: p.acc.withValues(alpha: .35),
        hoverColor: Colors.transparent,
        child: AnimatedScale(
          scale: selected ? 1.08 : 1,
          duration: const Duration(milliseconds: 350),
          curve: Motion.pop,
          child: SizedBox.square(
            dimension: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: p.text, width: 1.5),
                    ),
                  ),
                ),
                SizedBox.square(dimension: 38, child: DecoratedBox(decoration: fill)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Свой цвет: полоса оттенков. ponytail: только оттенок при постоянной насыщенности — полный подбор цвета добавим в настройках.
Future<void> _pickCustom(BuildContext context) async {
  final a = context.appearance, p = context.pal;
  var hue = a.accent.id == 'custom' ? HSVColor.fromColor(a.accent.dark).hue : 330.0;
  Color colorOf(double h) => HSVColor.fromAHSV(1, h, .55, 1).toColor();
  final picked = await showModalBottomSheet<Color>(
    context: context,
    backgroundColor: p.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (context) => StatefulBuilder(
      builder: (context, set) {
        final c = colorOf(hue);
        void at(Offset local, double width) => set(() => hue = (local.dx / width).clamp(0.0, 1.0) * 360);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'Свой цвет',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                LayoutBuilder(
                  builder: (context, box) {
                    // С клавиатуры: стрелки двигают оттенок на 10°.
                    return Focus(
                      autofocus: true,
                      onKeyEvent: (_, e) {
                        final step = e is KeyUpEvent
                            ? 0
                            : e.logicalKey == LogicalKeyboardKey.arrowRight
                            ? 10
                            : e.logicalKey == LogicalKeyboardKey.arrowLeft
                            ? -10
                            : 0;
                        if (step == 0) return KeyEventResult.ignored;
                        set(() => hue = (hue + step).clamp(0, 360));
                        return KeyEventResult.handled;
                      },
                      child: Builder(
                        builder: (context) {
                          final focused = Focus.of(context).hasFocus;
                          return Semantics(
                            slider: true,
                            label: 'Оттенок',
                            value: '${hue.round()}°',
                            child: GestureDetector(
                              onTapDown: (d) => at(d.localPosition, box.maxWidth),
                              onHorizontalDragUpdate: (d) => at(d.localPosition, box.maxWidth),
                              child: SizedBox(
                                height: 36,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(18),
                                          gradient: LinearGradient(colors: [for (var h = 0; h <= 360; h += 30) colorOf(h.toDouble())]),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: (hue / 360 * box.maxWidth - 16).clamp(0, box.maxWidth - 32),
                                      top: 2,
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: c,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: focused ? p.text : Colors.white, width: focused ? 4 : 3),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),
                Pill('Готово', primary: true, onTap: () => Navigator.of(context).pop(c)),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (picked != null) await a.setAccent(Accent.custom(picked));
}

/// Линейные иконки гайда в квадрате 48 × 48.
abstract final class GuideIcons {
  static const _r = Radius.circular(4);

  static Path chats() => Path()
    ..moveTo(8, 10)
    ..lineTo(28, 10)
    ..arcToPoint(const Offset(32, 14), radius: _r)
    ..lineTo(32, 24)
    ..arcToPoint(const Offset(28, 28), radius: _r)
    ..lineTo(16, 28)
    ..lineTo(9, 34)
    ..lineTo(9, 28)
    ..lineTo(8, 28)
    ..arcToPoint(const Offset(4, 24), radius: _r)
    ..lineTo(4, 14)
    ..arcToPoint(const Offset(8, 10), radius: _r)
    ..close()
    ..moveTo(36, 18)
    ..lineTo(40, 18)
    ..arcToPoint(const Offset(44, 22), radius: _r)
    ..lineTo(44, 32)
    ..arcToPoint(const Offset(40, 36), radius: _r)
    ..lineTo(39, 36)
    ..lineTo(39, 42)
    ..lineTo(32, 36)
    ..lineTo(24, 36)
    ..arcToPoint(const Offset(20, 32), radius: _r)
    ..lineTo(20, 30);

  static Path desktop() => Path()
    ..addRRect(RRect.fromLTRBR(4, 8, 44, 34, const Radius.circular(3)))
    ..moveTo(18, 42)
    ..lineTo(30, 42)
    ..moveTo(24, 34)
    ..lineTo(24, 42)
    ..addRect(const Rect.fromLTWH(18, 14, 5, 5))
    ..addRect(const Rect.fromLTWH(25, 14, 5, 5))
    ..addRect(const Rect.fromLTWH(18, 21, 5, 5))
    ..addRect(const Rect.fromLTWH(26, 22, 4, 4));

  static Path search() => Path()
    ..addOval(Rect.fromCircle(center: const Offset(21, 21), radius: 13))
    ..moveTo(31, 31)
    ..lineTo(43, 43)
    ..moveTo(15, 21)
    ..lineTo(27, 21)
    ..moveTo(15, 16)
    ..lineTo(23, 16);
}

/// Рисует [path] линией до доли [drawn] всей длины, контур за контуром.
class LineIcon extends CustomPainter {
  LineIcon(this.path, this.color, this.drawn);

  final Path path;
  final Color color;
  final double drawn;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final metrics = path.computeMetrics().toList();
    var left = metrics.fold(0.0, (s, m) => s + m.length) * drawn;
    for (final m in metrics) {
      if (left <= 0) break;
      canvas.drawPath(m.extractPath(0, left.clamp(0, m.length)), pen);
      left -= m.length;
    }
  }

  @override
  bool shouldRepaint(LineIcon old) => old.drawn != drawn || old.color != color;
}
