import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Настройки на телефоне: читаются при запуске, сохраняются сразу при изменении.
/// Уведомления, конфиденциальность и профиль после входа общие со всеми устройствами: их ведёт `Live`.
/// ponytail: один словарь значений.
class Prefs extends ChangeNotifier {
  Prefs._();

  /// Одна на приложение. Без [load] — значения по умолчанию (так в тестах).
  static final i = Prefs._();

  static const defaults = <String, Object>{
    // Оформление
    'reduce_motion': false,
    'text_size': 1, // индекс в [textSizes]
    'bubble_round': 2, // индекс в [bubbleRadii]; «Круглые» — привычный вид переписки
    'chat_bg': 'none', // id из Wallpaper.ids
    'chat_bg_photo': '', // путь к копии снимка в папке приложения
    'bar_labels': true, // подпись у выбранного раздела в нижнем меню
    'bar_fill': 'accent', // accent | gradient | contrast
    'bar_glass': true,
    'bar_action': 'new', // new | search | none — круг справа от меню
    // Чаты
    'enter_sends': true,
    'haptics': true,
    'voice_speed': 1.0,
    'full_swipe': 'archive', // archive | delete
    // Данные
    'autoload_photo': 'all', // all | wifi | never
    'autoload_voice': 'all',
    // Уведомления
    'n_private': true,
    'n_private_preview': true,
    'n_groups': true,
    'n_groups_preview': true,
    'n_mentions': true,
    'n_preview': 'full', // full | sender | none — что видно в уведомлении; на сервере одно на все чаты
    'n_mention_from': 'all', // all | known | none
    'n_badge': true,
    'n_quiet': false,
    'n_quiet_from': 23 * 60, // минуты от полуночи
    'n_quiet_to': 8 * 60,
    // Конфиденциальность: all | contacts | nobody
    'p_last_seen': 'all',
    'p_photo': 'all',
    'p_messages': 'all',
    'p_groups': 'contacts',
    'p_read': true,
    // Профиль
    'me_name': '',
    'me_login': '',
    'me_about': '',
  };

  static const textSizes = [13.5, 15.0, 17.0, 19.0];
  // Однострочный пузырь ~36 px: радиус 18 и больше уже даёт «таблетку», поэтому шаги внизу шкалы.
  static const bubbleRadii = [4.0, 11.0, 20.0];

  final _v = <String, Object>{};
  final _store = SharedPreferencesAsync();

  static Future<void> load() async {
    try {
      final stored = await i._store.getAll(allowList: {for (final k in defaults.keys) 'pref_$k'});
      for (final MapEntry(:key, :value) in stored.entries) {
        final k = key.substring(5);
        // Значение старого типа (после смены настройки) пропускаем — останется по умолчанию.
        if (value != null && value.runtimeType == defaults[k].runtimeType) i._v[k] = value;
      }
    } catch (_) {} // не прочитали — работаем на значениях по умолчанию
  }

  T get<T extends Object>(String key) => (_v[key] ?? defaults[key]!) as T;

  void set(String key, Object value) {
    assert(defaults[key]?.runtimeType == value.runtimeType, 'настройка $key: другой тип');
    _v[key] = value;
    notifyListeners();
    final k = 'pref_$key';
    unawaited(switch (value) {
      bool b => _store.setBool(k, b),
      int n => _store.setInt(k, n),
      double d => _store.setDouble(k, d),
      String s => _store.setString(k, s),
      _ => Future<void>.value(),
    }.catchError((_) {}));
  }

  /// Удаление аккаунта: всё к значениям по умолчанию.
  Future<void> reset() async {
    _v.clear();
    notifyListeners();
    await _store.clear(allowList: {for (final k in defaults.keys) 'pref_$k'}).catchError((_) {});
  }

  bool get reduceMotion => get('reduce_motion');

  /// Анимации убраны: настройкой или системным «Уменьшением движения». Для мест без контекста.
  bool get still => reduceMotion || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
  double get textSize => textSizes[get<int>('text_size')];
  double get bubbleRadius => bubbleRadii[get<int>('bubble_round')];
  bool get enterSends => get('enter_sends');
  double get voiceSpeed => get('voice_speed');
  bool get fullSwipeDeletes => get<String>('full_swipe') == 'delete';
  String get myName => get('me_name');
  bool get barLabels => get('bar_labels');
  String get barFill => get('bar_fill');
  bool get barGlass => get('bar_glass');
  String get barAction => get('bar_action');
}

/// Вибрация с оглядкой на настройку «Вибрация» в «Чатах».
abstract final class Haptic {
  static void selectionClick() => Prefs.i.get<bool>('haptics') ? HapticFeedback.selectionClick() : null;
  static void lightImpact() => Prefs.i.get<bool>('haptics') ? HapticFeedback.lightImpact() : null;
  static void mediumImpact() => Prefs.i.get<bool>('haptics') ? HapticFeedback.mediumImpact() : null;
}
