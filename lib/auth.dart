import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'appearance.dart';
import 'guide.dart';
import 'home.dart';
import 'live.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Один шаг входа: поле и его проверка на месте. Остальное проверяет сервер.
typedef _Step = ({String key, String label, String hint, String? Function(String) check});

/// Регистрация и вход: поля по одному, заполненное сереет и уходит вверх.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.register});

  final bool register;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final List<_Step> _steps = [
    (
      key: 'login',
      label: 'Логин',
      hint: 'masha_s',
      check: (v) => RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(v) ? null : 'От 3 до 24 знаков: латинские буквы, цифры и «_»',
    ),
    (
      key: 'pass',
      label: 'Пароль',
      hint: widget.register ? 'Не меньше 10 символов' : 'Пароль',
      check: (v) => v.length >= 10 ? null : widget.register ? 'Пароль не короче 10 символов' : 'Неверный логин или пароль',
    ),
    if (widget.register) ...[
      (key: 'name', label: 'Имя', hint: 'Как вас зовут', check: (v) => v.isEmpty ? 'Напишите имя: его увидят собеседники' : v.length > 40 ? 'Имя не длиннее 40 знаков' : null),
      (key: 'invite', label: 'Код приглашения', hint: 'Из приглашения', check: (v) => v.isEmpty ? 'Введите код из приглашения' : null),
    ],
  ];
  late final _text = [for (final _ in _steps) TextEditingController()];
  late final _focus = [for (final _ in _steps) FocusNode()];
  late final _shake = [for (final _ in _steps) 0];
  int _i = 0;
  bool _qr = false, _busy = false;
  String _error = '';

  bool get _last => _i == _steps.length - 1;

  /// Логин сервер хранит строчными; в пароле пробелы по краям — часть пароля.
  String _value(String key) {
    final i = _steps.indexWhere((s) => s.key == key), v = _text[i].text;
    return key == 'pass' ? v : key == 'login' ? v.trim().toLowerCase() : v.trim();
  }

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 700), () => mounted ? _focus[_i].requestFocus() : null);
  }

  @override
  void dispose() {
    for (final c in _text) {
      c.dispose();
    }
    for (final f in _focus) {
      f.dispose();
    }
    super.dispose();
  }

  /// Курсор остаётся в поле с ошибкой: его сразу можно исправить.
  void _fail(String text, {String? at}) {
    setState(() {
      if (at != null) _i = _steps.indexWhere((s) => s.key == at);
      _error = text;
      _shake[_i]++;
    });
    // Поле, к которому вернулись, включается только со следующим кадром.
    at == null ? _focus[_i].requestFocus() : WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focus[_i].requestFocus() : null);
  }

  Future<void> _submit() async {
    if (_busy) return;
    final wrong = _steps[_i].check(_value(_steps[_i].key));
    if (wrong != null) return _fail(wrong);
    if (!_last) {
      setState(() {
        _i++;
        _error = '';
      });
      Future.delayed(const Duration(milliseconds: 180), () => mounted ? _focus[_i].requestFocus() : null);
      return;
    }
    if (!Api.configured) return _fail('Эта сборка не подключена к серверу. Можно посмотреть Galinka без входа.');
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      widget.register
          ? await Live.register(username: _value('login'), password: _value('pass'), name: _value('name'), invite: _value('invite'))
          : await Live.signIn(_value('login'), _value('pass'));
      if (mounted) Navigator.of(context).pushReplacement(riseRoute(DoneScreen(register: widget.register)));
    } on ApiError catch (e) {
      // Занятый логин — к логину; остальное — к последнему полю, где человек и стоит.
      if (mounted) _fail(e.message, at: e.status == 409 ? 'login' : null);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _backTo(int i) {
    if (_busy || i >= _i) return;
    setState(() {
      _i = i;
      _error = '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focus[i].requestFocus() : null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, form = _form(p);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 4),
            Transform.translate(
              offset: const Offset(-12, 0),
              child: TapIcon(
                tooltip: 'Назад',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: p.text),
              ),
            ),
            const SizedBox(height: 8),
            Text(widget.register ? 'Регистрация' : 'Вход',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -.6, color: p.text)),
            const SizedBox(height: 32),
            // ponytail: QR-код пока нарисован; с настоящим сервером он бы обманывал, поэтому там его нет.
            if (!widget.register && !Api.configured) ...[
              Segmented(
                labels: const ['Логин', 'QR-код'],
                index: _qr ? 1 : 0,
                onChanged: (i, _) {
                  setState(() => _qr = i == 1);
                  _qr ? FocusScope.of(context).unfocus() : _focus[_i].requestFocus();
                },
              ),
              const SizedBox(height: 28),
            ],
            Expanded(child: widget.register || Api.configured ? form : _Panes(qr: _qr, mail: form, code: const _QrPane())),
          ]),
        ),
      ),
    );
  }

  Widget _form(Palette p) {
    const t = Duration(milliseconds: 500);
    // Прокрутка — для маленьких экранов: четыре поля регистрации и клавиатура.
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, s) in _steps.indexed)
          AnimatedSize(
            duration: t,
            curve: Motion.screen,
            alignment: Alignment.topCenter,
            child: i > _i
                ? const SizedBox(width: double.infinity)
                // Заполненное поле сереет, уменьшается и уходит вверх: внимание переходит на следующее.
                : GestureDetector(
                    onTap: () => _backTo(i),
                    child: AnimatedSlide(
                      offset: i < _i ? const Offset(0, -.12) : Offset.zero,
                      duration: t,
                      curve: Motion.screen,
                      child: AnimatedScale(
                        scale: i < _i ? .84 : 1,
                        alignment: Alignment.topLeft,
                        duration: t,
                        curve: Motion.screen,
                        child: AnimatedOpacity(
                          opacity: i < _i ? .42 : 1,
                          duration: t,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: i == 0 ? 1 : 0, end: 1),
                            duration: t,
                            curve: Motion.screen,
                            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child)),
                            child: _Shake(
                              _shake[i],
                              child: _Field(
                                label: s.label,
                                hint: s.hint,
                                controller: _text[i],
                                focus: _focus[i],
                                enabled: i == _i,
                                obscure: s.key == 'pass',
                                onSubmit: _submit,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 20),
          child: Text(_error, style: TextStyle(fontSize: 14, color: p.text)),
        ),
        const SizedBox(height: 18),
        // Кнопка сразу под полями: глаза не прыгают через экран, с клавиатурой она тоже видна.
        Pill(
          _busy ? (widget.register ? 'Создаём…' : 'Входим…') : !_last ? 'Далее' : widget.register ? 'Создать аккаунт' : 'Войти',
          primary: true,
          onTap: _submit,
        ),
        const SizedBox(height: 16),
      ]),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    required this.focus,
    required this.onSubmit,
    this.enabled = true,
    this.obscure = false,
  });

  final String label, hint;
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onSubmit;
  final bool enabled, obscure;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, under = UnderlineInputBorder(borderSide: BorderSide(color: p.line));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 13, color: p.text2)),
      TextField(
        controller: controller,
        focusNode: focus,
        enabled: enabled,
        obscureText: obscure,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        // Своё завершение ввода: обычное снимает фокус и прячет клавиатуру ещё до проверки.
        onEditingComplete: onSubmit,
        style: TextStyle(fontSize: 22, color: p.text),
        cursorColor: p.text,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
          hintText: hint,
          hintStyle: TextStyle(color: p.placeholder),
          enabledBorder: under,
          disabledBorder: under,
          focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.text)),
        ),
      ),
    ]);
  }
}

/// Поле с ошибкой коротко качается из стороны в сторону, когда растёт [count].
/// Поле при этом не пересоздаётся, иначе оно теряет фокус.
class _Shake extends StatelessWidget {
  const _Shake(this.count, {required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: count.toDouble()),
      duration: Motion.long,
      builder: (_, n, child) {
        final left = (count - n).clamp(0.0, 1.0);
        return Transform.translate(offset: Offset(6 * math.sin((1 - left) * math.pi * 4) * left, 0), child: child);
      },
      child: child,
    );
  }
}

/// Панели логина и QR едут вместе с бегунком.
class _Panes extends StatelessWidget {
  const _Panes({required this.qr, required this.mail, required this.code});

  final bool qr;
  final Widget mail, code;

  @override
  Widget build(BuildContext context) {
    const t = Duration(milliseconds: 500);
    Widget pane(Widget child, bool shown, Offset away) => Positioned.fill(
          child: IgnorePointer(
            ignoring: !shown,
            child: AnimatedSlide(
              offset: shown ? Offset.zero : away,
              duration: t,
              curve: Motion.screen,
              child: AnimatedOpacity(opacity: shown ? 1 : 0, duration: t, child: child),
            ),
          ),
        );
    return ClipRect(child: Stack(children: [pane(mail, !qr, const Offset(-1, 0)), pane(code, qr, const Offset(1, 0))]));
  }
}

class _QrPane extends StatelessWidget {
  const _QrPane();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(children: [
      SizedBox(width: 212, height: 212, child: CustomPaint(painter: _QrPainter(const Color(0xFF0B0B0C), const Color(0xFFF2F2F2)))),
      const SizedBox(height: 22),
      Text('Откройте Galinka там, где вы уже вошли:\nНастройки → Устройства → Сканировать.',
          textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.text2, height: 1.45)),
    ]);
  }
}

/// Узор-заглушка: настоящий код придёт с сервера. Всегда тёмный на светлом — так его читают камеры.
class _QrPainter extends CustomPainter {
  const _QrPainter(this.ink, this.paper);

  final Color ink, paper;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 25;
    final s = size.width / (n + 4), dark = Paint()..color = ink, light = Paint()..color = paper;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22)), light);
    var seed = 7;
    double rnd() => (seed = seed * 16807 % 2147483647) / 2147483647;
    bool finder(int x, int y) => (x < 8 && y < 8) || (x > n - 9 && y < 8) || (x < 8 && y > n - 9);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (!finder(x, y) && rnd() < .48) canvas.drawRect(Rect.fromLTWH((x + 2) * s, (y + 2) * s, s + .3, s + .3), dark);
      }
    }
    for (final (x, y) in [(0, 0), (n - 7, 0), (0, n - 7)]) {
      canvas
        ..drawRect(Rect.fromLTWH((x + 2) * s, (y + 2) * s, 7 * s, 7 * s), dark)
        ..drawRect(Rect.fromLTWH((x + 3) * s, (y + 3) * s, 5 * s, 5 * s), light)
        ..drawRect(Rect.fromLTWH((x + 4) * s, (y + 4) * s, 3 * s, 3 * s), dark);
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => false;
}

/// Галочка рисуется линией: сначала круг, потом сама галочка. Дальше — гайд после регистрации или чаты после входа.
class DoneScreen extends StatefulWidget {
  const DoneScreen({super.key, required this.register});

  final bool register;

  @override
  State<DoneScreen> createState() => _DoneScreenState();
}

class _DoneScreenState extends State<DoneScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();

  @override
  void initState() {
    super.initState();
    Session.enter();
    Future.delayed(const Duration(milliseconds: 2300), () {
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(riseRoute(widget.register ? const GuideScreen() : const HomeScreen()), (_) => false);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final v = _c.value, caption = Motion.screen.transform(((v - .6) / .4).clamp(0.0, 1.0));
            return Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 180, height: 180, child: CustomPaint(painter: _TickPainter(v, p.text))),
              const SizedBox(height: 28),
              Opacity(
                opacity: caption,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - caption)),
                  child: Column(children: [
                    Text(widget.register ? 'Аккаунт создан' : 'Вы вошли', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: p.text)),
                    const SizedBox(height: 4),
                    Text(widget.register ? 'Осталась пара мелочей' : 'Открываем чаты', style: TextStyle(color: p.text2)),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  const _TickPainter(this.v, this.color);

  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 200, ring = Motion.pen((v / .5).clamp(0.0, 1.0)), tick = Motion.pen(((v - .45) / .3).clamp(0.0, 1.0));
    canvas.scale(k);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (ring > 0) canvas.drawArc(Rect.fromCircle(center: const Offset(100, 100), radius: 90), -math.pi / 2, 2 * math.pi * ring, false, pen..strokeWidth = 2.5);
    if (tick > 0) {
      final path = Path()
        ..moveTo(58, 102)
        ..lineTo(88, 132)
        ..lineTo(146, 70);
      final m = path.computeMetrics().first;
      canvas.drawPath(m.extractPath(0, m.length * tick), pen..strokeWidth = 12);
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.v != v || old.color != color;
}
