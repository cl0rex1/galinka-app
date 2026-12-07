import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'theme.dart';
import 'widgets.dart';

String formatSeconds(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Сжать живую запись до [bars] столбиков: в каждом — самый громкий отрезок.
List<double> compressWave(List<double> wave, [int bars = 36]) {
  if (wave.length <= bars) return [...wave];
  return [
    for (var i = 0; i < bars; i++)
      wave.sublist(i * wave.length ~/ bars, math.max(i * wave.length ~/ bars + 1, (i + 1) * wave.length ~/ bars)).reduce(math.max),
  ];
}

/// Громкость в дБ (−160…0) → 0…1 для волны: тише −45 дБ — тишина.
double levelOf(double db) => ((db + 45) / 45).clamp(0.0, 1.0);

/// Запись с микрофона. В вебе [stop] отдаёт blob-ссылку, на устройстве — путь к файлу во временной папке.
class VoiceRecorder {
  final _r = AudioRecorder();
  StreamSubscription<Amplitude>? _amp;
  double level = 0;

  /// false — нет доступа к микрофону или записать не вышло.
  Future<bool> start() async {
    try {
      if (!await _r.hasPermission()) return false;
      const formats = [(AudioEncoder.aacLc, 'm4a'), (AudioEncoder.opus, 'webm'), (AudioEncoder.wav, 'wav')];
      final (enc, ext) = await (() async {
        for (final f in formats) {
          if (await _r.isEncoderSupported(f.$1)) return f;
        }
        return formats.last;
      })();
      final path = kIsWeb ? '' : '${(await getTemporaryDirectory()).path}/voice-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _r.start(RecordConfig(encoder: enc, numChannels: 1), path: path);
      level = 0;
      _amp = _r.onAmplitudeChanged(const Duration(milliseconds: 80)).listen((a) => level = levelOf(a.current));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> stop() async {
    await _amp?.cancel();
    return _r.stop();
  }

  Future<void> cancel() async {
    await _amp?.cancel();
    await _r.cancel();
  }

  void dispose() {
    _amp?.cancel();
    _r.dispose();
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

/// Голосовое в пузыре: кнопка, волна, время и скорость. Волна закрашивается по ходу; касание или протяжка по волне — перемотка.
class VoiceBody extends StatefulWidget {
  const VoiceBody({super.key, required this.wave, required this.seconds, required this.out, this.audio});

  final List<double> wave;
  final int seconds;
  final bool out;

  /// Запись; без неё (демо) голосовое «играет» по таймеру.
  final String? audio;

  @override
  State<VoiceBody> createState() => _VoiceBodyState();
}

/// 1×, 1,5×, 2× — с запятой, по-русски.
String _label(double v) => '${v == v.roundToDouble() ? v.toInt() : v.toString().replaceAll('.', ',')}×';

class _VoiceBodyState extends State<VoiceBody> with SingleTickerProviderStateMixin {
  /// Скорость одна на все голосовые, как в других мессенджерах: включил 2× — следующее тоже 2×.
  /// ponytail: живёт до перезапуска; сохранять в настройках, если попросят.
  static double _speed = 1;
  static const _speeds = [1.0, 1.5, 2.0];

  late final AnimationController _c = AnimationController(vsync: this, duration: _demoLength)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _c.value = 0;
    });

  AudioPlayer? _player;
  bool _playing = false;
  Duration _length = Duration.zero;

  bool get _on => _player == null ? _c.isAnimating : _playing;

  @override
  void initState() {
    super.initState();
    final a = widget.audio;
    if (a == null) return;
    _player = AudioPlayer()
      ..setReleaseMode(ReleaseMode.stop)
      ..setSource(kIsWeb ? UrlSource(a) : DeviceFileSource(a));
    // У записи из браузера длины в файле может не быть — тогда берём ту, что намерили при записи.
    _player!.onDurationChanged.listen((d) => _length = d);
    // События приходят и после dispose — отсюда проверки mounted.
    _player!.onPositionChanged.listen((pos) => mounted ? _c.value = (pos.inMilliseconds / _total.inMilliseconds).clamp(0.0, 1.0) : null);
    _player!.onPlayerStateChanged.listen((st) => mounted ? setState(() => _playing = st == PlayerState.playing) : null);
    _player!.onPlayerComplete.listen((_) => mounted ? _c.value = 0 : null);
  }

  Duration get _total => _length > Duration.zero ? _length : Duration(seconds: math.max(1, widget.seconds));

  /// Демо без записи «играет» таймером: на 2× он идёт вдвое быстрее.
  Duration get _demoLength => Duration(milliseconds: (widget.seconds * 1000 / _speed).round());

  @override
  void dispose() {
    _player?.dispose();
    _c.dispose();
    super.dispose();
  }

  void _toggle() {
    final pl = _player;
    if (pl == null) return _c.isAnimating ? _c.stop() : _c.forward().ignore();
    if (_playing) return pl.pause().ignore();
    // На iOS скорость, выставленная на паузе, сама запускает звук, поэтому ставим её после старта.
    pl.resume().then((_) => _speed != 1 ? pl.setPlaybackRate(_speed) : null).ignore();
  }

  void _nextSpeed() {
    HapticFeedback.selectionClick();
    setState(() => _speed = _speeds[(_speeds.indexOf(_speed) + 1) % _speeds.length]);
    final pl = _player;
    if (pl == null) {
      _c.duration = _demoLength;
      if (_c.isAnimating) _c.forward(); // продолжает с того же места уже с новой скоростью
    } else if (_playing) {
      pl.setPlaybackRate(_speed);
    }
  }

  void _seek(double x) {
    _c.value = x;
    _player?.seek(_total * x);
  }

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
          label: _on ? 'Пауза' : 'Слушать',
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
                child: Icon24(_on ? Ic.pause : Ic.play, key: ValueKey(_on), size: 20, color: onFg, stroke: 2.2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTapDown: (d) => _seek((d.localPosition.dx / width).clamp(0.0, 1.0)),
            onHorizontalDragUpdate: (d) => _seek((d.localPosition.dx / width).clamp(0.0, 1.0)),
            child: CustomPaint(
              size: Size(width, 26),
              painter: WavePainter(widget.wave, progress: _c.value, played: fg, rest: rest),
            ),
          ),
          const SizedBox(height: 2),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(
              formatSeconds(_on || _c.value > 0 ? (widget.seconds * _c.value).floor() : widget.seconds),
              style: TextStyle(fontSize: 12, color: meta, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            // Скорость появляется, когда голосовое начали слушать; касание — 1× → 1,5× → 2×.
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Motion.screen,
              child: _on || _c.value > 0
                  ? Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Semantics(
                        button: true,
                        label: 'Скорость ${_label(_speed)}',
                        excludeSemantics: true,
                        child: Press(
                          scale: .88,
                          child: GestureDetector(
                            onTap: _nextSpeed,
                            child: Container(
                              height: 18,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: meta.withValues(alpha: .16), borderRadius: BorderRadius.circular(9)),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                switchInCurve: Motion.pop,
                                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                                child: Text(
                                  _label(_speed),
                                  key: ValueKey(_speed),
                                  style: TextStyle(fontSize: 11, height: 1, fontWeight: FontWeight.w700, color: _speed == 1 ? meta : fg),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox(height: 18),
            ),
          ]),
        ]),
      ]),
    );
  }
}

/// Круглая кнопка поля ввода: стрелка, когда есть текст; иначе микрофон.
/// Отмена записи: кнопка краснеет, когда её тянут к порогу.
const _danger = Color(0xFFFF453A);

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
    this.onDown,
    this.onUp,
  });

  final bool hasText, recording, locked;
  final Offset drag;
  /// Текущая громкость 0..1; читается каждый кадр.
  final double Function() level;
  final VoidCallback onSend, onTapMic, onStart, onEnd;
  final ValueChanged<Offset> onMove;

  /// Палец лёг на микрофон / ушёл, не дотянув до записи: микрофон включается заранее, чтобы не съесть начало фразы.
  final VoidCallback? onDown, onUp;

  static const cancelAt = 120.0, lockAt = 90.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, arrow = hasText || locked;
    final lift = recording && !locked ? drag : Offset.zero;
    // Тянут влево — кнопка краснеет к порогу отмены: предупреждение до того, как запись пропадёт.
    final cancel = (-lift.dx / cancelAt).clamp(0.0, 1.0), red = Curves.easeIn.transform(cancel);
    final tint = Color.lerp(p.acc, _danger, red)!, icon = arrow ? Ic.send : Ic.mic;
    return RawGestureDetector(
      gestures: {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (r) => r.onTap = arrow ? onSend : onTapMic,
        ),
        // В закреплённой записи кнопка — только «Отправить»: долгое нажатие на неё начинало новую запись и стирало эту.
        if (!hasText && !locked)
          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 40)),
            (r) => r
              ..onLongPressDown = ((_) => onDown?.call())
              ..onLongPressCancel = onUp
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
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // Живое пятно: дышит и меняет форму вместе с громкостью.
                Positioned(
                  left: -58,
                  top: -58,
                  right: -58,
                  bottom: -58,
                  child: IgnorePointer(
                    child: AnimatedScale(
                      scale: recording ? 1 : .3,
                      duration: const Duration(milliseconds: 420),
                      curve: Motion.pop,
                      child: AnimatedOpacity(
                        opacity: recording ? 1 : 0,
                        duration: const Duration(milliseconds: 260),
                        child: recording ? RecordBlob(level: level, color: tint) : const SizedBox(),
                      ),
                    ),
                  ),
                ),
                Press(
                  scale: arrow ? .86 : 1,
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
                decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                // Микрофон ↔ «Отправить»: стрелка вкручивается с пружинкой, микрофон уходит быстро.
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  reverseDuration: const Duration(milliseconds: 140),
                  switchInCurve: Motion.pop,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (c, a) => RotationTransition(
                    turns: Tween(begin: -.2, end: 0.0).animate(a),
                    child: ScaleTransition(scale: a, child: FadeTransition(opacity: a.drive(CurveTween(curve: const Interval(0, .5))), child: c)),
                  ),
                  child: Icon24(icon, key: ValueKey(icon), color: red > .5 ? Colors.white : p.onAcc, stroke: arrow ? 2.2 : 1.8),
                ),
              ),
            ),
                ),
              ],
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
    // Полоса записи въезжает справа, от кнопки.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Motion.screen,
      builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(40 * (1 - v), 0), child: child)),
      child: SizedBox(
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
                  Expanded(child: LiveWave(wave, color: p.text2)),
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
                    child: _Shimmer(
                      base: p.text2,
                      shine: p.text,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon24(Ic.back, size: 16, color: Colors.white),
                        const SizedBox(width: 4),
                        const Text('Влево — отмена', style: TextStyle(fontSize: 14, color: Colors.white)),
                      ]),
                    ),
                  ),
                ),
        ),
      ]),
    ),
    );
  }
}

/// Волна идущей записи. Полоски едут влево каждый кадр, а не скачком на каждый замер,
/// новая полоска вырастает из нуля. Список [wave] пополняется снаружи раз в [sample].
class LiveWave extends StatefulWidget {
  const LiveWave(this.wave, {super.key, required this.color});

  final List<double> wave;
  final Color color;
  static const sample = Duration(milliseconds: 80);

  @override
  State<LiveWave> createState() => _LiveWaveState();
}

class _LiveWaveState extends State<LiveWave> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _shift = ValueNotifier(0.0);
  var _count = 0;
  var _at = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((now) {
      if (widget.wave.length != _count) {
        _count = widget.wave.length;
        _at = now;
      }
      _shift.value = ((now - _at).inMicroseconds / LiveWave.sample.inMicroseconds).clamp(0.0, 1.0);
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: const Size.fromHeight(24), painter: _LivePainter(widget.wave, _shift, widget.color)),
      );
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.wave, this.shift, this.color) : super(repaint: shift);

  final List<double> wave;
  final ValueNotifier<double> shift;
  final Color color;
  static const _step = 5.0, _w = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (wave.isEmpty) return;
    final f = shift.value, y = size.height / 2;
    final paint = Paint()
      ..color = color
      ..strokeWidth = _w
      ..strokeCap = StrokeCap.round;
    canvas.clipRect(Offset.zero & size);
    // Самая новая полоска у правого края; пока ждём следующий замер, всё съезжает на долю шага.
    for (var i = 0; i * _step < size.width + _step && i < wave.length; i++) {
      final v = wave[wave.length - 1 - i] * (i == 0 ? f : 1);
      final h = math.max(_w, v * size.height), x = size.width - _w / 2 - _step * (i - 1 + f);
      canvas.drawLine(Offset(x, y - h / 2 + _w / 2), Offset(x, y + h / 2 - _w / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_LivePainter old) => old.wave != wave || old.color != color;
}

/// Блик бежит по тексту слева направо — как на «сдвиньте, чтобы разблокировать».
class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.base, required this.shine, required this.child});

  final Color base, shine;
  final Widget child;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) => ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) {
        final x = -1 + 3 * _c.value;
        return LinearGradient(
          begin: Alignment(x - 1, 0),
          end: Alignment(x, 0),
          colors: [widget.base, widget.shine, widget.base],
          stops: const [0, .5, 1],
        ).createShader(r);
      },
      child: child,
    ),
  );
}

/// Пятно за кнопкой записи: два слоя с волнистым краем. Волны бегут по кругу,
/// их высота и размер пятна следуют за сглаженной громкостью.
class RecordBlob extends StatefulWidget {
  const RecordBlob({super.key, required this.level, required this.color});

  final double Function() level;
  final Color color;

  @override
  State<RecordBlob> createState() => _RecordBlobState();
}

class _RecordBlobState extends State<RecordBlob> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _t = 0, _level = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      setState(() {
        _t = elapsed.inMicroseconds / 1e6;
        _level += (widget.level() - _level) * .18; // сглаживание: пятно не дёргается от каждого скачка
      });
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _BlobPainter(_t, _level, widget.color));
}

class _BlobPainter extends CustomPainter {
  _BlobPainter(this.t, this.level, this.color);

  final double t, level;
  final Color color;

  Path _blob(Offset c, double r, double wobble, double speed, int seed) {
    final path = Path();
    for (var i = 0; i <= 72; i++) {
      final a = i / 72 * 2 * math.pi;
      final k = 1 +
          wobble *
              (math.sin(3 * a + t * speed + seed) * .5 + math.sin(5 * a - t * speed * 1.3 + seed * 2) * .3 + math.sin(2 * a + t * speed * .7) * .2);
      final pt = c + Offset(math.cos(a), math.sin(a)) * r * k;
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), base = size.shortestSide / 2;
    // Мягкий ореол
    canvas.drawCircle(
      c,
      base * (.74 + .24 * level),
      Paint()
        ..color = color.withValues(alpha: .28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawPath(_blob(c, base * (.6 + .3 * level), .05 + .12 * level, 1.6, 1), Paint()..color = color.withValues(alpha: .22));
    canvas.drawPath(_blob(c, base * (.5 + .16 * level), .04 + .08 * level, 2.3, 4), Paint()..color = color.withValues(alpha: .38));
  }

  @override
  bool shouldRepaint(_BlobPainter old) => true;
}

/// «Бас» под голосовое. В тишине лента стоит; на каждом ударе голоса — резком скачке громкости —
/// она подаётся вперёд и пружинит, от микрофона прокатывается ударная волна, цвета на миг
/// расслаиваются, телефон коротко толкает в руку. Сильнее удар — сильнее всё. Шейдер — shaders/bass.frag.
class BassThump extends StatefulWidget {
  const BassThump({super.key, required this.active, required this.level, required this.child});

  final bool active;

  /// Громкость 0…1, опрашивается каждый кадр.
  final double Function() level;
  final Widget child;

  @override
  State<BassThump> createState() => _BassThumpState();
}

class _BassThumpState extends State<BassThump> with SingleTickerProviderStateMixin {
  // Шейдеры для ImageFilter есть только у Impeller (iOS, Android); в вебе лента просто стоит.
  static final Future<ui.FragmentProgram>? _program = kIsWeb ? null : ui.FragmentProgram.fromAsset('shaders/bass.frag');
  ui.FragmentShader? _shader;
  late final Ticker _ticker;
  double _t = 0, _last = 0, _fast = 0, _slow = 0, _kickAt = -9, _punch = 0, _punchV = 0;
  final _waves = <(double, double)>[]; // (когда, сила)

  static const _waveLife = .9, _waveSpeed = 1100.0;

  @override
  void initState() {
    super.initState();
    _program?.then((p) => mounted ? setState(() => _shader = p.fragmentShader()) : null).ignore();
    _ticker = createTicker(_tick);
    if (widget.active) _ticker.start();
  }

  @override
  void didUpdateWidget(BassThump old) {
    super.didUpdateWidget(old);
    if (widget.active && !_ticker.isActive) {
      _last = 0;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1e6, dt = (now - _last).clamp(0.0, .033);
    _last = now;
    _t += dt;
    final lv = widget.active ? widget.level() : 0.0;
    // Удар — когда быстрая громкость заметно обгоняет медленную.
    _fast += (lv - _fast) * .5;
    _slow += (lv - _slow) * .05;
    final hit = _fast - _slow;
    if (widget.active && hit > .1 && _fast > .22 && _t - _kickAt > .2) {
      _kickAt = _t;
      final power = math.min(1.0, hit * 2.2 + _fast * .5);
      _waves.add((_t, power));
      if (_waves.length > 3) _waves.removeAt(0);
      _punchV += power * .55; // пинок пружине
      power > .55 ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact();
    }
    _waves.removeWhere((w) => _t - w.$1 > _waveLife);
    // Пружина толчка: быстрый удар, пара затухающих покачиваний.
    _punchV += (-420 * _punch - 16 * _punchV) * dt;
    _punch += _punchV * dt;
    if (!widget.active && _waves.isEmpty && _punch.abs() < .0005 && _punchV.abs() < .005) {
      _punch = _punchV = 0;
      _ticker.stop();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sh = _shader;
    final idle = _waves.isEmpty && _punch.abs() < .0005;
    if (sh == null || idle || MediaQuery.disableAnimationsOf(context)) return widget.child;
    return LayoutBuilder(builder: (context, c) {
      final r = [0.0, 0.0, 0.0], s = [0.0, 0.0, 0.0];
      for (var i = 0; i < _waves.length; i++) {
        final age = _t - _waves[i].$1, q = age / _waveLife;
        r[i] = 30 + age * _waveSpeed;
        s[i] = _waves[i].$2 * (1 - q) * (1 - q);
      }
      sh
        ..setFloat(2, c.maxWidth - 30) // микрофон — под правым нижним углом ленты
        ..setFloat(3, c.maxHeight + 30)
        ..setFloat(4, _punch.clamp(-.02, .06))
        ..setFloat(5, r[0])
        ..setFloat(6, r[1])
        ..setFloat(7, r[2])
        ..setFloat(8, s[0])
        ..setFloat(9, s[1])
        ..setFloat(10, s[2])
        ..setFloat(11, MediaQuery.devicePixelRatioOf(context));
      return ImageFiltered(imageFilter: ui.ImageFilter.shader(sh), child: widget.child);
    });
  }
}
