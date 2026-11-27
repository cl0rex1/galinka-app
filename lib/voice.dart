import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'theme.dart';

String formatSeconds(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Сжать живую запись до [bars] столбиков: в каждом — самый громкий отрезок.
List<double> compressWave(List<double> wave, [int bars = 36]) {
  if (wave.length <= bars) return [...wave];
  return [
    for (var i = 0; i < bars; i++)
      wave.sublist(i * wave.length ~/ bars, math.max(i * wave.length ~/ bars + 1, (i + 1) * wave.length ~/ bars)).reduce(math.max),
  ];
}

/// Громкость с микрофона. ponytail: пока синтетическая — плавный шум вместо звука;
/// настоящую запись подключим пакетом record вместе с сервером, форма волны останется той же.
class FakeLevel {
  final _r = math.Random();
  double _v = .3, _t = 0;

  double next() {
    _t += .35;
    final target = .18 + .82 * (math.sin(_t) * .5 + .5) * (.35 + .65 * _r.nextDouble());
    return _v += (target - _v) * .45;
  }
}

/// Столбики волны; сыгранная часть — цветом [played].
class WavePainter extends CustomPainter {
  WavePainter(this.wave, {required this.progress, required this.played, required this.rest});

  final List<double> wave;
  final double progress;
  final Color played, rest;

  @override
  void paint(Canvas canvas, Size size) {
    if (wave.isEmpty) return;
    final step = size.width / wave.length, w = math.min(3.0, step * .6);
    final paint = Paint()
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < wave.length; i++) {
      final h = math.max(w, wave[i] * size.height), x = step * (i + .5), y = size.height / 2;
      paint.color = (i + .5) / wave.length <= progress ? played : rest;
      canvas.drawLine(Offset(x, y - h / 2 + w / 2), Offset(x, y + h / 2 - w / 2), paint);
    }
  }

  @override
  bool shouldRepaint(WavePainter old) => old.progress != progress || old.wave != wave || old.played != played || old.rest != rest;
}

/// Голосовое в пузыре: кнопка, волна, время. Волна закрашивается по ходу; тап по волне — перемотка.
class VoiceBody extends StatefulWidget {
  const VoiceBody({super.key, required this.wave, required this.seconds, required this.out});

  final List<double> wave;
  final int seconds;
  final bool out;

  @override
  State<VoiceBody> createState() => _VoiceBodyState();
}

class _VoiceBodyState extends State<VoiceBody> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(seconds: widget.seconds))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _c.value = 0;
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _toggle() => _c.isAnimating ? _c.stop() : _c.forward();

  @override
  Widget build(BuildContext context) {
    final p = context.pal, out = widget.out;
    final fg = out ? p.onAcc : p.acc, onFg = out ? p.acc : p.onAcc;
    final rest = (out ? p.onAcc : p.text).withValues(alpha: .3), meta = out ? p.onAcc.withValues(alpha: .62) : p.text2;
    final width = widget.wave.length * 4.5;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          button: true,
          label: _c.isAnimating ? 'Пауза' : 'Слушать',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _toggle,
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Icon24(_c.isAnimating ? Ic.pause : Ic.play, key: ValueKey(_c.isAnimating), size: 20, color: onFg, stroke: 2.2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTapDown: (d) => _c.value = (d.localPosition.dx / width).clamp(0.0, 1.0),
            onHorizontalDragUpdate: (d) => _c.value = (d.localPosition.dx / width).clamp(0.0, 1.0),
            child: CustomPaint(
              size: Size(width, 26),
              painter: WavePainter(widget.wave, progress: _c.value, played: fg, rest: rest),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatSeconds(_c.isAnimating || _c.value > 0 ? (widget.seconds * _c.value).floor() : widget.seconds),
            style: TextStyle(fontSize: 12, color: meta, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ]),
      ]),
    );
  }
}

/// Круглая кнопка поля ввода: стрелка, когда есть текст; иначе микрофон.
/// Удержание микрофона пишет голосовое: влево — отмена, вверх — запись без рук.
class MicButton extends StatelessWidget {
  const MicButton({
    super.key,
    required this.hasText,
    required this.recording,
    required this.locked,
    required this.drag,
    required this.level,
    required this.onSend,
    required this.onTapMic,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
  });

  final bool hasText, recording, locked;
  final Offset drag;
  final double level;
  final VoidCallback onSend, onTapMic, onStart, onEnd;
  final ValueChanged<Offset> onMove;

  static const cancelAt = 120.0, lockAt = 90.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, arrow = hasText || locked;
    final lift = recording && !locked ? drag : Offset.zero;
    return RawGestureDetector(
      gestures: {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (r) => r.onTap = arrow ? onSend : onTapMic,
        ),
        if (!hasText)
          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 180)),
            (r) => r
              ..onLongPressStart = ((_) => onStart())
              ..onLongPressMoveUpdate = ((d) => onMove(d.offsetFromOrigin))
              ..onLongPressEnd = ((_) => onEnd()),
          ),
      },
      child: Semantics(
        button: true,
        label: arrow ? 'Отправить' : 'Записать голосовое',
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          // Замок над кнопкой: тянешь вверх — запись продолжается без пальца.
          Positioned(
            bottom: 60,
            child: AnimatedOpacity(
              opacity: recording && !locked ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Transform.translate(
                offset: Offset(0, math.max(-30, lift.dy * .3)),
                child: Container(
                  width: 40,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line2)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon24(Ic.lock, size: 18, color: p.text2),
                    const SizedBox(height: 6),
                    Icon24(Ic.up, size: 16, color: p.text2),
                  ]),
                ),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(lift.dx.clamp(-cancelAt, 0), lift.dy.clamp(-lockAt, 0)),
            child: AnimatedScale(
              scale: recording && !locked ? 1.55 : 1,
              duration: const Duration(milliseconds: 260),
              curve: Motion.pop,
              // Свечение дышит вместе с громкостью — как светящийся стеклянный блок.
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.acc,
                  shape: BoxShape.circle,
                  boxShadow: recording
                      ? [
                          BoxShadow(color: p.acc.withValues(alpha: .45), blurRadius: 18 + 26 * level, spreadRadius: 2 + 8 * level),
                          BoxShadow(color: p.acc.withValues(alpha: .25), blurRadius: 60, spreadRadius: 6),
                        ]
                      : const [],
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                  child: Icon24(arrow ? Ic.send : Ic.mic, key: ValueKey(arrow), color: p.onAcc, stroke: arrow ? 2.2 : 1.8),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Поле ввода во время записи: точка и время, подсказка «влево — отмена» или живая волна, когда запись закреплена.
class RecordBar extends StatelessWidget {
  const RecordBar({super.key, required this.seconds, required this.wave, required this.locked, required this.dragX, required this.onCancel});

  final int seconds;
  final List<double> wave;
  final bool locked;
  final double dragX;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, fade = (1 + dragX / MicButton.cancelAt).clamp(0.0, 1.0);
    final tail = wave.length > 40 ? wave.sublist(wave.length - 40) : wave;
    return SizedBox(
      height: 44,
      child: Row(children: [
        const SizedBox(width: 16),
        // Точка мигает раз в секунду.
        AnimatedOpacity(
          opacity: seconds.isEven ? 1 : .25,
          duration: const Duration(milliseconds: 400),
          child: Container(width: 9, height: 9, decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle)),
        ),
        const SizedBox(width: 8),
        Text(formatSeconds(seconds), style: TextStyle(fontSize: 15, color: p.text, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(width: 12),
        Expanded(
          child: locked
              ? Row(children: [
                  Expanded(
                    child: CustomPaint(
                      size: const Size.fromHeight(24),
                      painter: WavePainter(tail, progress: 1, played: p.text2, rest: p.text2),
                    ),
                  ),
                  TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(foregroundColor: p.text2, splashFactory: NoSplash.splashFactory),
                    child: const Text('Отмена'),
                  ),
                ])
              : Opacity(
                  opacity: fade,
                  child: Transform.translate(
                    offset: Offset(dragX * .5, 0),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon24(Ic.back, size: 16, color: p.text2),
                      const SizedBox(width: 4),
                      Text('Влево — отмена', style: TextStyle(fontSize: 14, color: p.text2)),
                    ]),
                  ),
                ),
        ),
      ]),
    );
  }
}
