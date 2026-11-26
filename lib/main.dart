import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'appearance.dart';
import 'intro.dart';

/// `--dart-define=FORCE_INTRO=true` показывает вступление каждый раз — для проверки.
const _forceIntro = bool.fromEnvironment('FORCE_INTRO');
const _introSeenKey = 'intro_seen';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = SharedPreferencesAsync();
  final (seen, appearance) = await (prefs.getBool(_introSeenKey), Appearance.load()).wait;
  runApp(GalinkaApp(
    appearance: appearance,
    firstLaunch: _forceIntro || !(seen ?? false),
    ready: _load(),
    onIntroSeen: () => prefs.setBool(_introSeenKey, true),
  ));
}

/// Загрузка приложения, пока идёт вступление: база, сеанс, первые чаты.
/// ponytail: пока грузить нечего; вступление держит минимум четыре сообщения само.
Future<void> _load() async {}

class GalinkaApp extends StatelessWidget {
  const GalinkaApp({super.key, required this.appearance, required this.firstLaunch, required this.ready, required this.onIntroSeen});

  final Appearance appearance;
  final bool firstLaunch;
  final Future<void> ready;
  final VoidCallback onIntroSeen;

  @override
  Widget build(BuildContext context) {
    return AppearanceHost(
      appearance: appearance,
      builder: (context, p) => MaterialApp(
        title: 'Galinka',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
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
        home: IntroScreen(firstLaunch: firstLaunch, ready: ready, onSeen: onIntroSeen),
      ),
    );
  }
}
