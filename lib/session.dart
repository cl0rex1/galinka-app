import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

/// Вошёл ли человек (или выбрал «Без входа»): тогда приложение открывается сразу на чатах.
/// ponytail: только отметка на устройстве; токен входа появится с сервером (этап 3).
abstract final class Session {
  static const _key = 'signed_in';
  static final _prefs = SharedPreferencesAsync();

  static Future<bool> load() async {
    try {
      return await _prefs.getBool(_key) ?? false;
    } catch (_) {
      return false; // не прочитали — покажем вступление, это безопасно
    }
  }

  static void enter() => unawaited(_prefs.setBool(_key, true).catchError((_) {}));

  static void leave() => unawaited(_prefs.remove(_key).catchError((_) {}));
}
