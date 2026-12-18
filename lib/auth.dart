import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'guide.dart';
import 'home.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Регистрация и вход: сначала почта, потом пароль. При входе можно выбрать QR-код.
/// ponytail: сервер пока не подключён — вход по почте появится на сервере отдельно.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.register});

  final bool register;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController(), _pass = TextEditingController();
  final _emailFocus = FocusNode(), _passFocus = FocusNode();
  bool _second = false, _qr = false;
  String _error = '';
  int _shakeMail = 0, _shakePass = 0;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 700), () => mounted ? _emailFocus.requestFocus() : null);
  }

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _emailFocus.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  /// Курсор остаётся в поле с ошибкой: его сразу можно исправить.
  void _fail(String text) {
    setState(() {
      _error = text;
      _second ? _shakePass++ : _shakeMail++;
    });
    (_second ? _passFocus : _emailFocus).requestFocus();
  }

  void _submit() {
    if (!_second) {
      if (!_emailPattern.hasMatch(_email.text.trim())) return _fail('Проверьте адрес почты');
      setState(() {
        _second = true;
        _error = '';
      });
      Future.delayed(const Duration(milliseconds: 180), () => mounted ? _passFocus.requestFocus() : null);
      return;
    }
    if (_pass.text.length < 10) return _fail(widget.register ? 'Пароль не короче 10 символов' : 'Неверная почта или пароль');
    Navigator.of(context).pushReplacement(riseRoute(DoneScreen(register: widget.register)));
  }

  void _backToEmail() {
    if (!_second) return;
    setState(() {
      _second = false;
      _error = '';
    });
    _emailFocus.requestFocus();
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
            if (!widget.register) ...[
              Segmented(
                labels: const ['Почта', 'QR-код'],
                index: _qr ? 1 : 0,
                onChanged: (i, _) {
                  setState(() => _qr = i == 1);
                  _qr ? FocusScope.of(context).unfocus() : (_second ? _passFocus : _emailFocus).requestFocus();
                },
              ),
              const SizedBox(height: 28),
            ],
            Expanded(child: widget.register ? form : _Panes(qr: _qr, mail: form, code: const _QrPane())),
          ]),
        ),
      ),
    );
  }

  Widget _form(Palette p) {
    const t = Duration(milliseconds: 500);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Заполненная почта сереет, уменьшается и уходит вверх: внимание переходит на пароль.
      GestureDetector(
        onTap: _backToEmail,
        child: AnimatedSlide(
          offset: _second ? const Offset(0, -.12) : Offset.zero,
          duration: t,
          curve: Motion.screen,
          child: AnimatedScale(
            scale: _second ? .84 : 1,
            alignment: Alignment.topLeft,
            duration: t,
            curve: Motion.screen,
            child: AnimatedOpacity(
              opacity: _second ? .42 : 1,
              duration: t,
              child: _Shake(
                _shakeMail,
                child: _Field(
                  label: 'Почта',
                  hint: 'name@gmail.com',
                  controller: _email,
                  focus: _emailFocus,
                  enabled: !_second,
                  keyboard: TextInputType.emailAddress,
                  onSubmit: _submit,
                ),
              ),
            ),
          ),
        ),
      ),
      AnimatedSize(
        duration: t,
        curve: Motion.screen,
        alignment: Alignment.topCenter,
        child: !_second
            ? const SizedBox(width: double.infinity)
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: t,
                curve: Motion.screen,
                builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child)),
                child: _Shake(
                  _shakePass,
                  child: _Field(
                    label: 'Пароль',
                    hint: widget.register ? 'Не меньше 10 символов' : 'Пароль',
                    controller: _pass,
                    focus: _passFocus,
                    obscure: true,
                    onSubmit: _submit,
                  ),
                ),
              ),
      ),
      const SizedBox(height: 12),
      SizedBox(height: 20, child: Text(_error, style: TextStyle(fontSize: 14, color: p.text))),
      const SizedBox(height: 18),
      // Кнопка сразу под полями: глаза не прыгают через экран, с клавиатурой она тоже видна.
      Pill(_second ? (widget.register ? 'Создать аккаунт' : 'Войти') : 'Далее', primary: true, onTap: _submit),
    ]);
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
    this.keyboard,
  });

  final String label, hint;
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onSubmit;
  final bool enabled, obscure;
  final TextInputType? keyboard;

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
        keyboardType: keyboard,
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

/// Панели почты и QR едут вместе с бегунком.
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
                    Text(widget.register ? 'Осталось пара мелочей' : 'Открываем чаты', style: TextStyle(color: p.text2)),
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
