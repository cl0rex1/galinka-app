import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'crash.dart';
import 'guide.dart';
import 'icons.dart';
import 'intro.dart';
import 'session.dart';
import 'widgets.dart';

/// Настройки: оформление, журнал ошибок, выход. ponytail: остальные разделы — с подключением к серверу.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Row(children: [
              IconButton(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
              Text('Настройки', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
            ]),
          ),
          const Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppearancePicker(center: false),
                SizedBox(height: 32),
                _CrashLog(),
                SizedBox(height: 32),
                _SignOut(),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// `--dart-define=CRASH_TEST=true`: кнопка, которая роняет экран, — проверить экран сбоя и журнал.
const _crashTest = bool.fromEnvironment('CRASH_TEST');

/// Журнал ошибок: сколько записей, скопировать отчёт для поддержки, очистить.
class _CrashLog extends StatelessWidget {
  const _CrashLog();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ValueListenableBuilder(
      valueListenable: Crash.log,
      builder: (context, log, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Журнал ошибок', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
        const SizedBox(height: 6),
        Text(
          log.isEmpty ? 'Ошибок не было' : 'Записей: ${log.length}, последняя ${log.last.substring(0, 16).replaceFirst('T', ' в ')}',
          style: TextStyle(fontSize: 15, color: p.text),
        ),
        if (log.isNotEmpty || _crashTest)
          Wrap(spacing: 4, children: [
            if (log.isNotEmpty) ...[
              QuietButton('Скопировать отчёт', onTap: () async {
                await Crash.copy();
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Отчёт скопирован')));
              }),
              QuietButton('Очистить', onTap: Crash.clear),
            ],
            if (_crashTest)
              QuietButton('Проверить сбой', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _Boom()))),
          ]),
      ]),
    );
  }
}

class _Boom extends StatelessWidget {
  const _Boom();

  @override
  Widget build(BuildContext context) => throw StateError('Проверка экрана сбоя');
}

/// «Выйти»: следующий запуск снова начнётся со вступления. Сейчас тоже возвращает к нему.
class _SignOut extends StatelessWidget {
  const _SignOut();

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: QuietButton('Выйти', onTap: () {
          Session.leave();
          Navigator.of(context).pushAndRemoveUntil(
            riseRoute(IntroScreen(firstLaunch: false, ready: Future.value(), onSeen: () {})),
            (_) => false,
          );
        }),
      );
}
