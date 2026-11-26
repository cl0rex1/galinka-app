import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'intro.dart';
import 'theme.dart';

/// `--dart-define=FORCE_INTRO=true` показывает вступление каждый раз — для проверки.
const _forceIntro = bool.fromEnvironment('FORCE_INTRO');
const _introSeenKey = 'intro_seen';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = SharedPreferencesAsync();
  final seen = !_forceIntro && (await prefs.getBool(_introSeenKey) ?? false);
  runApp(GalinkaApp(
    firstLaunch: !seen,
    ready: _load(),
    onIntroSeen: () => prefs.setBool(_introSeenKey, true),
  ));
}

/// Загрузка приложения, пока идёт вступление: база, сеанс, первые чаты.
/// ponytail: пока грузить нечего; вступление держит минимум четыре сообщения само.
Future<void> _load() async {}

class GalinkaApp extends StatelessWidget {
  const GalinkaApp({super.key, required this.firstLaunch, required this.ready, required this.onIntroSeen});

  final bool firstLaunch;
  final Future<void> ready;
  final VoidCallback onIntroSeen;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Galinka',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: G.bg,
        canvasColor: G.bg,
        colorScheme: const ColorScheme.dark(surface: G.bg, primary: G.text, onPrimary: G.bg, error: G.text),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        textSelectionTheme: const TextSelectionThemeData(cursorColor: G.text, selectionColor: Color(0x55F2F2F2)),
      ),
      home: IntroScreen(firstLaunch: firstLaunch, ready: ready, onSeen: onIntroSeen),
    );
  }
}
