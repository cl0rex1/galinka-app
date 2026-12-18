import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'appearance.dart';
import 'crash.dart';
import 'home.dart';
import 'intro.dart';
import 'live.dart';
import 'prefs.dart';
import 'session.dart';
import 'widgets.dart';

/// `--dart-define=FORCE_INTRO=true` показывает вступление каждый раз — для проверки.
const _forceIntro = bool.fromEnvironment('FORCE_INTRO');
const _introSeenKey = 'intro_seen';

/// `--dart-define=FRAME_STATS=true`: собрать время кадров за первые 12 секунд, вывести сводку и закрыться.
const _frameStats = bool.fromEnvironment('FRAME_STATS');

void _measureFrames() {
  final build = <int>[], raster = <int>[];
  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      build.add(t.buildDuration.inMicroseconds);
      raster.add(t.rasterDuration.inMicroseconds);
    }
  });
  Future.delayed(const Duration(seconds: 12), () {
    String sum(List<int> v) {
      final s = [...v]..sort();
      int q(double f) => s[((s.length - 1) * f).round()];
      return 'p50 ${q(.5)} мкс, p90 ${q(.9)}, p99 ${q(.99)}, макс ${s.last}';
    }
    final slow = [for (var i = 0; i < build.length; i++) if (build[i] + raster[i] > 16667) i].length;
    stdout.writeln('КАДРЫ: ${build.length}, дольше 16.7 мс: $slow');
    stdout.writeln('build: ${sum(build)}');
    stdout.writeln('raster: ${sum(raster)}');
    exit(0);
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Crash.install();
  // Android 15+ сам растягивает приложение под строку состояния и полоску жестов, Android 14 и раньше — нет:
  // там полоска внизу оставалась чёрной даже в светлой теме. Включаем то же поведение везде.
  if (!kIsWeb && Platform.isAndroid) await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  if (_frameStats) _measureFrames();
  final prefs = SharedPreferencesAsync();
  final (seen, appearance, signedIn, _) = await (prefs.getBool(_introSeenKey), Appearance.load(), Session.load(), Prefs.load()).wait;
  if (signedIn && !_forceIntro) await Live.restore();
  Live.onExpired = () {
    Session.leave();
    _navigator.currentState?.pushAndRemoveUntil(riseRoute(IntroScreen(firstLaunch: false, ready: Future.value(), onSeen: () {})), (_) => false);
  };
  runApp(GalinkaApp(
    appearance: appearance,
    firstLaunch: _forceIntro || !(seen ?? false),
    signedIn: signedIn && !_forceIntro,
    ready: _load(),
    onIntroSeen: () => prefs.setBool(_introSeenKey, true),
  ));
}

/// Загрузка приложения, пока идёт вступление: база, сеанс, первые чаты.
/// ponytail: пока грузить нечего; вступление держит минимум четыре сообщения само.
Future<void> _load() async {}

/// Отозванный сеанс возвращает ко входу с любого экрана.
final _navigator = GlobalKey<NavigatorState>();

class GalinkaApp extends StatelessWidget {
  const GalinkaApp(
      {super.key, required this.appearance, required this.firstLaunch, required this.signedIn, required this.ready, required this.onIntroSeen});

  final Appearance appearance;
  final bool firstLaunch;

  /// Уже входил или выбрал «Без входа» — сразу чаты, без вступления.
  final bool signedIn;
  final Future<void> ready;
  final VoidCallback onIntroSeen;

  @override
  Widget build(BuildContext context) {
    return AppearanceHost(
      appearance: appearance,
      builder: (context, p) => MaterialApp(
        navigatorKey: _navigator,
        title: 'Galinka',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'Golos Text',
          brightness: p.brightness,
          scaffoldBackgroundColor: p.bg,
          canvasColor: p.bg,
          colorScheme: ColorScheme(
            brightness: p.brightness,
            primary: p.acc,
            onPrimary: p.onAcc,
            secondary: p.text,
            onSecondary: p.bg,
            surface: p.bg,
            onSurface: p.text,
            error: p.text,
            onError: p.bg,
          ),
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          textSelectionTheme: TextSelectionThemeData(cursorColor: p.text, selectionColor: p.acc.withValues(alpha: .35), selectionHandleColor: p.acc),
        ),
        // «Меньше анимации» из настроек действует как системное «Уменьшение движения».
        builder: (context, child) => ListenableBuilder(
          listenable: Prefs.i,
          builder: (context, _) {
            final mq = MediaQuery.of(context);
            final dark = p.brightness == Brightness.dark, icons = dark ? Brightness.light : Brightness.dark;
            // Строка состояния и полоска жестов прозрачные, значки — под тему приложения, а не системы.
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: icons,
                statusBarBrightness: p.brightness,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarDividerColor: Colors.transparent,
                systemNavigationBarIconBrightness: icons,
                systemStatusBarContrastEnforced: false,
                systemNavigationBarContrastEnforced: false,
              ),
              child: MediaQuery(data: mq.copyWith(disableAnimations: mq.disableAnimations || Prefs.i.reduceMotion), child: child!),
            );
          },
        ),
        home: signedIn ? const HomeScreen() : IntroScreen(firstLaunch: firstLaunch, ready: ready, onSeen: onIntroSeen),
      ),
    );
  }
}
