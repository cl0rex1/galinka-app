import 'dart:async';

import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'auth.dart';
import 'home.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

const _introAsset = 'assets/animations/galinka_intro.json';
const _aspect = 1400 / 480;

/// Доля композиции, к которой переход G → Galinka уже завершён и логотип зафиксирован (кадр ~100 из 156).
const _revealAt = 0.64;

/// Первый запуск: кинетический переход G → Galinka, затем снизу появляются кнопки.
/// Следующие запуски и режим «Меньше анимации»: сразу финальный логотип Galinka и кнопки.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.firstLaunch, required this.ready, required this.onSeen});

  final bool firstLaunch;
  final Future<void> ready;
  final VoidCallback onSeen;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> with TickerProviderStateMixin {
  late final AnimationController _lottie = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late final AnimationController _dive = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  bool _entry = false, _done = false, _skipped = false, _busy = false, _readyDone = false, _loaded = false;

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _lottie.addListener(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _lottie
      ..removeListener(_onTick)
      ..dispose();
    _dive.dispose();
    super.dispose();
  }

  void _onTick() {
    if (!_done && _readyDone && _lottie.value >= _revealAt) {
      _finish();
    }
  }

  Future<void> _run() async {
    await widget.ready;
    if (!mounted) return;
    _readyDone = true;
    if (!widget.firstLaunch || _reduce || _skipped) {
      _finish(snap: true);
      return;
    }
    if (_loaded && _lottie.value >= _revealAt) {
      _finish();
    }
  }

  void _onLoaded(LottieComposition composition) {
    if (!mounted) return;
    _loaded = true;
    _lottie.duration = composition.duration;
    if (_done || !widget.firstLaunch || _reduce || _skipped) {
      _lottie.value = 1;
      if (_readyDone) _finish(snap: true);
      return;
    }
    _lottie.forward(from: 0);
  }

  void _finish({bool snap = false}) {
    if (_done || !mounted) return;
    _done = true;
    if (snap) _lottie.value = 1;
    setState(() => _entry = true);
    widget.onSeen();
  }

  Future<void> _skip() async {
    if (_skipped || _done) return;
    _skipped = true;
    await widget.ready;
    _finish(snap: true);
  }

  void _guest() {
    if (_busy || !_entry) return;
    Session.enter();
    Navigator.of(context).pushAndRemoveUntil(riseRoute(const HomeScreen()), (_) => false);
  }

  /// Логотип мягко уходит вперёд, уступая место экрану входа или регистрации.
  Future<void> _enter(bool register) async {
    if (_busy || !_entry) return;
    _busy = true;
    final reduce = _reduce, nav = Navigator.of(context);
    if (!reduce) {
      setState(() => _entry = false);
      unawaited(_dive.forward(from: 0));
      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!mounted) return;
    }
    final closed = nav.push(arriveRoute(AuthScreen(register: register), reduce: reduce));
    if (!reduce) {
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (!mounted) return;
      _dive.value = 0;
      setState(() => _entry = true);
    }
    await closed;
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final p = context.pal;
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        final logoW = (c.maxWidth * .96).clamp(240.0, 480.0);
        return Stack(children: [
          Positioned.fill(
            child: Align(
              alignment: const Alignment(0, -.12),
              child: AnimatedBuilder(
                animation: _dive,
                builder: (context, child) {
                  final v = Motion.dive.transform(_dive.value);
                  return Opacity(
                    opacity: (1 - v).clamp(0.0, 1.0),
                    child: Transform.scale(scale: 1 + .24 * v, child: child),
                  );
                },
                child: Semantics(
                  label: 'Galinka',
                  image: true,
                  child: SizedBox(
                    width: logoW,
                    child: AspectRatio(
                      aspectRatio: _aspect,
                      child: Lottie.asset(
                        _introAsset,
                        controller: _lottie,
                        repeat: false,
                        fit: BoxFit.contain,
                        onLoaded: _onLoaded,
                        delegates: LottieDelegates(
                          values: [
                            ValueDelegate.color(const ['**'], value: p.text),
                            ValueDelegate.strokeColor(const ['**'], value: p.text),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: pad.top + 6,
            right: 12,
            child: IgnorePointer(
              ignoring: _done,
              child: AnimatedOpacity(
                opacity: _done || !widget.firstLaunch ? 0 : 1,
                duration: Motion.ms(300),
                child: QuietButton('Пропустить', onTap: _skip),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: pad.bottom + 34,
            child: IgnorePointer(
              ignoring: !_entry,
              child: AnimatedSlide(
                offset: _entry ? Offset.zero : const Offset(0, .22),
                duration: Duration(milliseconds: _entry ? 650 : 260),
                curve: _entry ? Motion.screen : Curves.easeIn,
                child: AnimatedOpacity(
                  opacity: _entry ? 1 : 0,
                  duration: Duration(milliseconds: _entry ? 500 : 260),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Pill('Регистрация', primary: true, onTap: () => _enter(true)),
                    const SizedBox(height: 10),
                    Pill('Вход', onTap: () => _enter(false)),
                    const SizedBox(height: 4),
                    // Сразу к чатам, без почты, пароля и гайда.
                    QuietButton('Без входа', onTap: _guest),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}
