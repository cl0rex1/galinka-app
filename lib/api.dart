import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient;
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

typedef Json = Map<String, dynamic>;

/// Отказ сервера или сети. [message] можно показывать человеку; [status] 0 — до сервера не достучались.
class ApiError implements Exception {
  const ApiError(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => 'ApiError $status: $message';
}

/// Запросы к серверу Galinka. Адрес задаёт сборка: `--dart-define=SERVER=http://192.168.0.10:3020`.
/// В вебе адрес не нужен: сервер отвечает на том же домене, а вход держится на cookie.
abstract final class Api {
  static String server = const String.fromEnvironment('SERVER');

  /// Сервер закрывает простаивающее соединение через 5 секунд. Закрываем раньше сами:
  /// иначе запрос иногда уходит в уже закрытое и падает, хотя связь есть.
  static http.Client client = kIsWeb ? http.Client() : IOClient(HttpClient()..idleTimeout = const Duration(seconds: 4));

  /// Токен входа. В вебе его нет: там сеанс в HttpOnly-cookie, и скрипты его не видят.
  static String? token;

  static bool get configured => kIsWeb || server.isNotEmpty;

  static http.Request _request(String method, String path, Map<String, String>? query, Object? body) {
    final root = kIsWeb && server.isEmpty ? Uri.base.resolve('/') : Uri.parse('$server/');
    final r = http.Request(method, root.resolve('api$path').replace(queryParameters: query));
    if (!kIsWeb) {
      r.headers['X-Session'] = 'token';
      r.headers['User-Agent'] = 'Galinka/${defaultTargetPlatform.name}';
    }
    if (token case final t?) r.headers['Authorization'] = 'Bearer $t';
    if (body is Uint8List) {
      r.headers['Content-Type'] = 'application/octet-stream';
      r.bodyBytes = body;
    } else if (body != null) {
      r.headers['Content-Type'] = 'application/json';
      r.body = jsonEncode(body);
    }
    return r;
  }

  static const _offline = ApiError(0, 'Нет связи с сервером. Проверьте интернет и попробуйте ещё раз.');

  /// [body] — JSON или байты.
  static Future<dynamic> call(String method, String path, {Map<String, String>? query, Object? body, Duration wait = const Duration(seconds: 20)}) =>
      _send(_request(method, path, query, body), wait);

  /// Один файл формой — так сервер принимает аватарки.
  static Future<dynamic> form(String path, Uint8List file, String name) {
    final r = _request('POST', path, null, null);
    return _send(
      http.MultipartRequest('POST', r.url)
        ..headers.addAll(r.headers)
        ..files.add(http.MultipartFile.fromBytes('file', file, filename: name)),
      const Duration(seconds: 60),
    );
  }

  /// Файл целиком; [onProgress] — доля от 0 до 1. Минута без новых данных — связь пропала.
  static Future<Uint8List> download(String path, {Map<String, String>? query, void Function(double)? onProgress}) async {
    const quiet = Duration(seconds: 60);
    try {
      final res = await client.send(_request('GET', path, query, null)).timeout(quiet);
      if (res.statusCode != 200) {
        await res.stream.drain<void>();
        throw ApiError(res.statusCode, res.statusCode == 404 ? 'Этого файла уже нет.' : 'Файл не скачался. Попробуйте ещё раз.');
      }
      final out = BytesBuilder(copy: false), size = res.contentLength ?? 0;
      await for (final part in res.stream.timeout(quiet)) {
        out.add(part);
        if (size > 0) onProgress?.call(out.length / size);
      }
      return out.takeBytes();
    } on ApiError {
      rethrow;
    } on Exception {
      throw _offline;
    }
  }

  static Future<dynamic> _send(http.BaseRequest request, Duration wait) async {
    final http.Response res;
    try {
      res = await client.send(request).then(http.Response.fromStream).timeout(wait);
    } on TimeoutException {
      throw _offline;
    } on Exception {
      throw _offline; // SocketException, ClientException и прочие сетевые
    }
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      data = null; // прокси мог ответить страницей вместо JSON
    }
    if (res.statusCode < 300) return data;
    throw ApiError(res.statusCode, data is Map && data['error'] is String ? data['error'] as String : 'Сервер не ответил. Попробуйте ещё раз.');
  }

  /// Живые события одним соединением. Сервер шлёт отметку раз в 25 секунд: тишина в минуту — связь пропала.
  static Stream<Json> events() async* {
    final http.StreamedResponse res;
    try {
      res = await client.send(_request('GET', '/events', null, null)).timeout(const Duration(seconds: 20));
    } on Exception {
      throw _offline;
    }
    if (res.statusCode != 200) throw ApiError(res.statusCode, 'Сервер не открыл поток событий.');
    final lines = res.stream.timeout(const Duration(seconds: 60)).transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in lines) {
      if (!line.startsWith('data: ')) continue;
      final data = jsonDecode(line.substring(6));
      if (data is Json && data['type'] is String) yield data;
    }
  }
}
