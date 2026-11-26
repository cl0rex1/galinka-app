import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// Цвета одной темы с выбранным акцентом. Значения — из packages/design_tokens/tokens.json.
@immutable
class Palette {
  const Palette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.text,
    required this.text2,
    required this.line,
    required this.line2,
    required this.bubbleIn,
    required this.placeholder,
    required this.acc,
    required this.onAcc,
  });

  final Brightness brightness;
  final Color bg, surface, text, text2, line, line2, bubbleIn, placeholder, acc, onAcc;

  static Palette of(Brightness b, Color acc) => b == Brightness.dark
      ? Palette(
          brightness: b,
          bg: const Color(0xFF0B0B0C),
          surface: const Color(0xFF141415),
          text: const Color(0xFFF2F2F2),
          text2: const Color(0xFF8C8C8C),
          line: const Color(0xFF2E2E2E),
          line2: const Color(0xFF3C3C3C),
          bubbleIn: const Color(0xFF1E1E20),
          placeholder: const Color(0xFF4A4A4A),
          acc: acc,
          onAcc: onColor(acc))
      : Palette(
          brightness: b,
          bg: const Color(0xFFF5F4F1),
          surface: const Color(0xFFFFFFFF),
          text: const Color(0xFF111112),
          text2: const Color(0xFF5C5B58),
          line: const Color(0xFFE2E0DB),
          line2: const Color(0xFFCFCCC6),
          bubbleIn: const Color(0xFFEFEDE9),
          placeholder: const Color(0xFFA3A19C),
          acc: acc,
          onAcc: onColor(acc));

  /// Текст на акценте: чёрный или белый — у кого контраст с ним выше.
  static Color onColor(Color c) => c.computeLuminance() > .179 ? const Color(0xFF0B0B0C) : const Color(0xFFFFFFFF);

  static Palette lerp(Palette a, Palette b, double t) {
    Color l(Color x, Color y) => Color.lerp(x, y, t)!;
    return Palette(
      brightness: t < .5 ? a.brightness : b.brightness,
      bg: l(a.bg, b.bg),
      surface: l(a.surface, b.surface),
      text: l(a.text, b.text),
      text2: l(a.text2, b.text2),
      line: l(a.line, b.line),
      line2: l(a.line2, b.line2),
      bubbleIn: l(a.bubbleIn, b.bubbleIn),
      placeholder: l(a.placeholder, b.placeholder),
      acc: l(a.acc, b.acc),
      onAcc: t < .5 ? a.onAcc : b.onAcc, // текст на акценте меняется сразу, иначе на полпути он нечитаем
    );
  }
}

/// Акцент — пара для тёмной и светлой темы: на светлом фоне яркий тон блёкнет, поэтому там он глубже.
class Accent {
  const Accent(this.id, this.name, this.dark, this.light);

  final String id, name;
  final Color dark, light;

  Color forBrightness(Brightness b) => b == Brightness.dark ? dark : light;

  static const all = [
    Accent('mono', 'Галинка', Color(0xFFF2F2F2), Color(0xFF111112)),
    Accent('kalina', 'Калина', Color(0xFFFF7A6B), Color(0xFFC4322B)),
    Accent('lilac', 'Сирень', Color(0xFFB9A2FF), Color(0xFF6E4FD8)),
    Accent('mint', 'Мята', Color(0xFF62D9A8), Color(0xFF187650)),
    Accent('ice', 'Лёд', Color(0xFF8CC8FF), Color(0xFF2A6FD1)),
    Accent('amber', 'Янтарь', Color(0xFFFFC266), Color(0xFFA86400)),
  ];

  /// Свой цвет: в тёмной теме как есть, в светлой затемняется, пока контраст с фоном не станет ≥ 4.5.
  factory Accent.custom(Color c) {
    var hsl = HSLColor.fromColor(c);
    const base = Color(0xFFF5F4F1);
    double contrast(Color x) => (base.computeLuminance() + .05) / (x.computeLuminance() + .05);
    while (contrast(hsl.toColor()) < 4.5 && hsl.lightness > .05) {
      hsl = hsl.withLightness(hsl.lightness - .02);
    }
    return Accent('custom', 'Свой цвет', c, hsl.toColor());
  }
}

enum ThemeChoice { dark, light, system }

/// Тема и акцент человека; хранятся на устройстве.
class Appearance extends ChangeNotifier {
  Appearance._(this._prefs, this.theme, this.accent);

  final SharedPreferencesAsync _prefs;
  ThemeChoice theme;
  Accent accent;

  /// Круговая смена темы от точки нажатия; ставит [_RevealHost].
  Future<void> Function(Offset from, VoidCallback apply)? _reveal;

  static Future<Appearance> load() async {
    final prefs = SharedPreferencesAsync();
    final theme = ThemeChoice.values.asNameMap()[await prefs.getString('theme')] ?? ThemeChoice.dark;
    final id = await prefs.getString('accent'), custom = await prefs.getInt('accent_custom');
    final accent = id == 'custom' && custom != null
        ? Accent.custom(Color(custom))
        : Accent.all.firstWhere((a) => a.id == id, orElse: () => Accent.all.first);
    return Appearance._(prefs, theme, accent);
  }

  Brightness brightness(Brightness platform) => switch (theme) {
        ThemeChoice.dark => Brightness.dark,
        ThemeChoice.light => Brightness.light,
        ThemeChoice.system => platform,
      };

  Future<void> setTheme(ThemeChoice value, {Offset? from, required Brightness platform}) async {
    if (value == theme) return;
    final flips = brightness(platform) != switch (value) { ThemeChoice.dark => Brightness.dark, ThemeChoice.light => Brightness.light, ThemeChoice.system => platform };
    void apply() {
      theme = value;
      notifyListeners();
    }

    from != null && flips && _reveal != null ? await _reveal!(from, apply) : apply();
    await _prefs.setString('theme', value.name);
  }

  Future<void> setAccent(Accent value) async {
    accent = value;
    notifyListeners();
    await _prefs.setString('accent', value.id);
    if (value.id == 'custom') await _prefs.setInt('accent_custom', value.dark.toARGB32());
  }
}

class _Scope extends InheritedWidget {
  _Scope({required this.appearance, required this.palette, required super.child})
      : theme = appearance.theme,
        accent = appearance.accent.id;

  final Appearance appearance;
  final Palette palette;
  final ThemeChoice theme; // «Как в системе» может не менять палитру, но переключатель должен перерисоваться
  final String accent;

  @override
  bool updateShouldNotify(_Scope old) => old.palette != palette || old.theme != theme || old.accent != accent;
}

extension AppearanceOf on BuildContext {
  Palette get pal => dependOnInheritedWidgetOfExactType<_Scope>()!.palette;
  Appearance get appearance => dependOnInheritedWidgetOfExactType<_Scope>()!.appearance;
}

/// Раздаёт палитру вниз по дереву. Смена акцента перетекает плавно,
/// смена тёмной и светлой темы раскрывается кругом от нажатой кнопки.
class AppearanceHost extends StatefulWidget {
  const AppearanceHost({super.key, required this.appearance, required this.builder});

  final Appearance appearance;
  final Widget Function(BuildContext context, Palette palette) builder;

  @override
  State<AppearanceHost> createState() => _AppearanceHostState();
}

class _AppearanceHostState extends State<AppearanceHost> with TickerProviderStateMixin {
  late final _blend = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  late final _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  final _boundary = GlobalKey();
  Palette? _from, _last;
  ui.Image? _old;
  Offset _center = Offset.zero;

  Palette _target(BuildContext context) {
    final b = widget.appearance.brightness(MediaQuery.platformBrightnessOf(context));
    return Palette.of(b, widget.appearance.accent.forBrightness(b));
  }

  @override
  void initState() {
    super.initState();
    widget.appearance
      ..addListener(_changed)
      .._reveal = _reveal;
    _blend.addListener(() => setState(() {}));
    _ring.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    widget.appearance
      ..removeListener(_changed)
      .._reveal = null;
    _blend.dispose();
    _ring.dispose();
    _old?.dispose();
    super.dispose();
  }

  void _changed() {
    final last = _last;
    if (last == null || _target(context).brightness != last.brightness || MediaQuery.disableAnimationsOf(context)) {
      setState(() => _from = null);
      return;
    }
    _from = last; // перетекаем от того, что было на экране
    _blend.forward(from: 0);
  }

  Palette _current(BuildContext context) {
    final target = _target(context);
    return _from != null && _blend.isAnimating ? Palette.lerp(_from!, target, Motion.screen.transform(_blend.value)) : target;
  }

  /// Снимок старой темы лежит сверху, а в нём растёт дыра, через которую видна новая.
  Future<void> _reveal(Offset from, VoidCallback apply) async {
    if (MediaQuery.disableAnimationsOf(context)) return apply();
    final box = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (box == null) return apply();
    final image = await box.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    if (!mounted) return;
    setState(() {
      _old = image;
      _center = box.globalToLocal(from);
    });
    apply();
    await _ring.forward(from: 0);
    if (!mounted) return;
    setState(() => _old = null);
    image.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _last = _current(context);
    return _Scope(
      appearance: widget.appearance,
      palette: palette,
      child: Stack(textDirection: TextDirection.ltr, children: [
        RepaintBoundary(key: _boundary, child: Builder(builder: (context) => widget.builder(context, palette))),
        if (_old != null)
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _RevealPainter(_old!, _center, Motion.screen.transform(_ring.value)))),
          ),
      ]),
    );
  }
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.image, this.center, this.t);

  final ui.Image image;
  final Offset center;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final far = [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)]
        .map((c) => (c - center).distance)
        .reduce((a, b) => a > b ? a : b);
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), Offset.zero & size, Paint());
    canvas.drawCircle(center, far * t, Paint()..blendMode = BlendMode.clear);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RevealPainter old) => old.t != t || old.image != image;
}
