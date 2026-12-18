import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Журнал ошибок на устройстве. Ловит всё, что раньше роняло экран молча,
/// хранит последние [_keep] записей между запусками; отчёт копируется из настроек или с экрана сбоя.
/// ponytail: только на устройстве; отправка на сервер — с подключением сервера (этап 3).
abstract final class Crash {
  static const _key = 'crash_log', _keep = 50;
  static final _prefs = SharedPreferencesAsync();

  /// Записи, новые в конце. Слушается настройками.
  static final log = ValueNotifier<List<String>>(const []);

  static Future<void> install() async {
    try {
      log.value = await _prefs.getStringList(_key) ?? const [];
    } catch (_) {} // журнал не должен мешать запуску
    final present = FlutterError.onError;
    FlutterError.onError = (d) {
      present?.call(d);
      record(d.exception, d.stack, where: d.context?.toDescription());
    };
    PlatformDispatcher.instance.onError = (e, s) {
      record(e, s);
      return true; // обработано: приложение продолжает работать
    };
    ErrorWidget.builder = (d) => CrashView(d.exception);
  }

  static void record(Object error, StackTrace? stack, {String? where}) {
    final top = (stack?.toString() ?? '').split('\n').where((l) => l.trim().isNotEmpty).take(8).join('\n');
    final entry = [DateTime.now().toIso8601String().substring(0, 19), ?where, '$error', if (top.isNotEmpty) top].join('\n');
    final next = [...log.value, entry];
    log.value = next.length > _keep ? next.sublist(next.length - _keep) : next;
    unawaited(_prefs.setStringList(_key, log.value).catchError((_) {}));
  }

  static String report() => [
        'Galinka, ${defaultTargetPlatform.name}${kIsWeb ? ' (веб)' : ''}, записей: ${log.value.length}',
        ...log.value.reversed,
      ].join('\n\n---\n');

  static Future<void> copy() => Clipboard.setData(ClipboardData(text: report()));

  static void clear() {
    log.value = const [];
    unawaited(_prefs.remove(_key).catchError((_) {}));
  }
}

/// Вместо красного или серого экрана: что случилось и что можно сделать.
/// Строится и там, где выше нет ни темы, ни навигатора, поэтому цвета свои, а кнопки простые.
class CrashView extends StatefulWidget {
  const CrashView(this.error, {super.key});

  final Object error;

  @override
  State<CrashView> createState() => _CrashViewState();
}

class _CrashViewState extends State<CrashView> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    const fg = Color(0xFFF2F2F2), fg2 = Color(0xFF8C8C8C);
    final nav = Navigator.maybeOf(context);
    Widget button(String label, VoidCallback onTap) => Semantics(
          button: true,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFF3A3A3A))),
              child: Text(label, style: const TextStyle(fontSize: 15, color: fg)),
            ),
          ),
        );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF141415),
        child: LayoutBuilder(builder: (context, box) {
          // В узком месте (строка, кнопка) — только короткая пометка.
          if (box.maxHeight < 200 || box.maxWidth < 220) {
            return const Center(child: Text('Ошибка', maxLines: 1, style: TextStyle(fontSize: 12, color: fg2, decoration: TextDecoration.none)));
          }
          return DefaultTextStyle(
            style: const TextStyle(fontFamily: 'Golos Text', decoration: TextDecoration.none),
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Что-то пошло не так', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: fg)),
                  const SizedBox(height: 8),
                  const Text(
                    'Ошибка записана в журнал. Скопируйте отчёт и пришлите его нам, так мы быстрее её найдём.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.35, color: fg2),
                  ),
                  const SizedBox(height: 20),
                  Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                    if (nav != null && nav.canPop()) button('Назад', () => nav.maybePop()),
                    button(_copied ? 'Скопировано' : 'Скопировать отчёт', () async {
                      await Crash.copy();
                      if (mounted) setState(() => _copied = true);
                    }),
                  ]),
                  const SizedBox(height: 20),
                  Text('${widget.error}', maxLines: 4, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: fg2)),
                ]),
              ),
            ),
          );
        }),
      ),
    );
  }
}
