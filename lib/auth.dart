import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 700), () => mounted ? _emailFocus.requestFocus() : null);
  }

  @override
  void dispose() {
    for (final c in [_email, _pass]) {
      c.dispose();
    }
    _emailFocus.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  void _fail(String text) => setState(() {
        _error = text;
        _shake++;
      });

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
    final form = _form();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 4),
            Transform.translate(
              offset: const Offset(-12, 0),
              child: IconButton(
                tooltip: 'Назад',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: G.text),
              ),
            ),
            const SizedBox(height: 8),
            Text(widget.register ? 'Регистрация' : 'Вход',
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -.6, color: G.text)),
            const SizedBox(height: 32),
            if (!widget.register) ...[
              _Toggle(qr: _qr, onChanged: (v) {
                setState(() => _qr = v);
                v ? FocusScope.of(context).unfocus() : (_second ? _passFocus : _emailFocus).requestFocus();
              }),
              const SizedBox(height: 28),
            ],
            Expanded(child: widget.register ? form : _Panes(qr: _qr, mail: form, code: const _QrPane())),
          ]),
        ),
      ),
    );
  }

  Widget _form() {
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
                key: ValueKey(_second ? -1 : _shake),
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
                  key: ValueKey(_shake),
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
      SizedBox(height: 20, child: Text(_error, style: const TextStyle(fontSize: 14, color: G.text))),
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
    const under = UnderlineInputBorder(borderSide: BorderSide(color: G.line));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 13, color: G.text2)),
      TextField(
        controller: controller,
        focusNode: focus,
        enabled: enabled,
        obscureText: obscure,
        keyboardType: keyboard,
        autocorrect: false,
        onSubmitted: (_) => onSubmit(),
        style: const TextStyle(fontSize: 22, color: G.text),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
          hintText: hint,
          hintStyle: const TextStyle(color: G.placeholder),
          enabledBorder: under,
          disabledBorder: under,
          focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: G.text)),
        ),
      ),
    ]);
  }
}

/// Поле с ошибкой коротко качается из стороны в сторону.
class _Shake extends StatelessWidget {
  const _Shake({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final first = key == const ValueKey(0) || key == const ValueKey(-1);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: first ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 400),
      builder: (_, v, child) => Transform.translate(offset: Offset(6 * math.sin(v * math.pi * 4) * (1 - v), 0), child: child),
      child: child,
    );
  }
}

/// «Почта / QR-код»: бегунок едет под подписями, как вкладки в нынешнем приложении.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.qr, required this.onChanged});

  final bool qr;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value) => Expanded(
          child: Semantics(
            selected: qr == value,
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(value),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 300),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: qr == value ? G.bg : G.text2),
                  child: Text(label),
                ),
              ),
            ),
          ),
        );
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: G.line2)),
      child: Stack(children: [
        AnimatedAlign(
          alignment: qr ? Alignment.centerRight : Alignment.centerLeft,
          duration: const Duration(milliseconds: 500),
          curve: Motion.screen,
          child: FractionallySizedBox(
            widthFactor: .5,
            heightFactor: 1,
            child: DecoratedBox(decoration: BoxDecoration(color: G.text, borderRadius: BorderRadius.circular(18))),
          ),
        ),
        Row(children: [tab('Почта', false), tab('QR-код', true)]),
      ]),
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
  Widget build(BuildContext context) => const Column(children: [
        SizedBox(width: 212, height: 212, child: CustomPaint(painter: _QrPainter())),
        SizedBox(height: 22),
        Text('Откройте Galinka там, где вы уже вошли:\nНастройки → Устройства → Сканировать.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: G.text2, height: 1.45)),
      ]);
}

/// Узор-заглушка: настоящий код придёт с сервера.
class _QrPainter extends CustomPainter {
  const _QrPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const n = 25;
    final s = size.width / (n + 4), dark = Paint()..color = G.bg, light = Paint()..color = G.text;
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

/// Галочка рисуется линией: сначала круг, потом сама галочка.
class DoneScreen extends StatefulWidget {
  const DoneScreen({super.key, required this.register});

  final bool register;

  @override
  State<DoneScreen> createState() => _DoneScreenState();
}

class _DoneScreenState extends State<DoneScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) {
              final v = _c.value, caption = Motion.screen.transform(((v - .6) / .4).clamp(0.0, 1.0));
              return Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 180, height: 180, child: CustomPaint(painter: _TickPainter(v))),
                const SizedBox(height: 28),
                Opacity(
                  opacity: caption,
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - caption)),
                    child: Column(children: [
                      Text(widget.register ? 'Аккаунт создан' : 'Вы вошли',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: G.text)),
                      const SizedBox(height: 4),
                      const Text('Открываем чаты', style: TextStyle(color: G.text2)),
                    ]),
                  ),
                ),
              ]);
            },
          ),
        ),
      );
}

class _TickPainter extends CustomPainter {
  const _TickPainter(this.v);

  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 200, ring = Motion.pen((v / .5).clamp(0.0, 1.0)), tick = Motion.pen(((v - .45) / .3).clamp(0.0, 1.0));
    canvas.scale(k);
    final pen = Paint()
      ..color = G.text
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
  bool shouldRepaint(_TickPainter old) => old.v != v;
}
