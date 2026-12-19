import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'cipher.dart';

/// Файл сообщения на сервере; [info] — его полное описание, с ним файл пересылается.
typedef RemoteFile = ({String id, String name, int size, Json info});

/// Снимок на сервере: [thumb] — крошечная копия, она видна, пока грузится сам снимок.
@immutable
class RemotePhoto {
  const RemotePhoto(this.id, {this.name = 'Фото.jpg', this.thumb});

  final String id, name;
  final Uint8List? thumb;

  ImageProvider get image => RemoteImage('/files/$id');

  @override
  bool operator ==(Object other) => other is RemotePhoto && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// То, что уходит на сервер. Помнит, докуда дошло: повтор продолжает с того же места.
class Outgoing {
  Outgoing(this.name, this.type, this.bytes, {this.asFile = false, Uint8List? key, String? id}) : key = key ?? FileCipher.newKey(), id = id ?? newId();

  /// Пересылка файла, который уже лежит на сервере зашифрованным: загружать нечего, достаточно передать ключ.
  Outgoing.ready(Json this.info, {String? id})
      : name = info['name'] as String,
        type = info['mime'] as String,
        bytes = Uint8List(0),
        asFile = info['as_file'] == true,
        key = base64Decode(info['key'] as String),
        id = id ?? newId(),
        fileId = info['id'] as String,
        sealed = true,
        kept = true;

  /// Голосовое: сервер узнаёт его по имени, а формат — по содержимому.
  factory Outgoing.voice(Uint8List bytes) {
    final (ext, type) = bytes.length > 8 && String.fromCharCodes(bytes, 4, 8) == 'ftyp'
        ? ('m4a', 'audio/mp4')
        : bytes.isNotEmpty && bytes[0] == 0x1a
        ? ('webm', 'audio/webm')
        : ('wav', 'audio/wav');
    return Outgoing('Голосовое-${DateTime.now().millisecondsSinceEpoch}.$ext', type, bytes);
  }

  factory Outgoing.photo(Uint8List bytes) => Outgoing('Фото.jpg', 'image/jpeg', withoutPlace(bytes));

  /// Больше сервер не принимает.
  static const limit = 100 * 1024 * 1024;

  final String name, type;
  final Uint8List bytes;

  /// Отправить как есть, файлом: без показа картинкой и без перекодирования.
  final bool asFile;

  /// Ключ, которым файл закрыт на телефоне, пока не ушёл, и на сервере, если чат зашифрован.
  final Uint8List key;

  /// Номер сообщения, если снимок в зашифрованном альбоме не последний.
  final String id;
  Json? info;
  String? uploadId, fileId;

  /// Загружается зашифрованным.
  bool sealed = false;

  /// Загружать нечего: файл пересылается.
  bool get ready => bytes.isEmpty;
  bool get photo => type.startsWith('image/') && !asFile;

  Future<Uint8List>? _closed;
  Future<Uint8List> get closed => _closed ??= FileCipher.seal(key, bytes);

  /// Закрытая копия больше не нужна.
  void free() => _closed = null;

  /// Копия лежит в базе неотправленного.
  bool kept = false;
}

/// Файлы с сервера. Файл по номеру не меняется, поэтому скачанное один раз берётся с устройства.
abstract final class Media {
  /// Отправленное в этом сеансе: своё фото не скачивается обратно.
  static final local = <String, Uint8List>{};

  /// Своё фото ушло: показываем его из памяти и раскрываем заранее, чтобы кадр в ленте не мигнул.
  static void sent(String id, Uint8List b) {
    local['/files/$id'] = b;
    ResizeImage(RemoteImage('/files/$id'), width: 720).resolve(ImageConfiguration.empty).addListener(ImageStreamListener((i, _) => i.dispose(), onError: (_, _) {}));
  }

  /// Ключи зашифрованных файлов, по номеру файла: приходят внутри сообщений. На диске такой файл лежит закрытым.
  static final keys = <String, Uint8List>{};

  static final _loading = <String, Future<Uint8List>>{};

  static String fileUrl(String id) => Uri.base.resolve('/api/files/$id?inline=1').toString();

  // Временная папка: система сама чистит её, когда на телефоне кончается место.
  static Future<Directory> get _dir async => Directory('${(await getTemporaryDirectory()).path}/galinka-files');
  static Future<File> _file(String path) async => File('${(await _dir).path}/${path.replaceAll(RegExp(r'[^\w.-]'), '_')}');

  /// Содержимое по пути API: `/files/номер` или `/avatars/номер`.
  static Future<Uint8List> bytes(String path, {void Function(double)? onProgress}) async {
    if (local[path] case final b?) return b;
    // Скобки обязательны: вернув сам future, whenComplete ждал бы себя вечно.
    return _loading[path] ??= _get(path, onProgress).whenComplete(() {
      _loading.remove(path);
    });
  }

  static Future<Uint8List> _get(String path, void Function(double)? onProgress) async {
    final b = await _raw(path, onProgress), key = keys[path.split('/').last];
    if (key == null) return b;
    try {
      return await FileCipher.open(key, b);
    } on FormatException {
      if (!kIsWeb) await (await _file(path)).delete().then<void>((_) {}, onError: (_) {}); // вдруг испортилось здесь, а не на сервере
      throw const ApiError(500, 'Файл повреждён и не открылся.');
    }
  }

  static Future<Uint8List> _raw(String path, void Function(double)? onProgress) async {
    if (kIsWeb) return Api.download(path, onProgress: onProgress); // кэш ведёт сам браузер
    final file = await _file(path);
    if (await file.exists()) return file.readAsBytes();
    final b = await Api.download(path, onProgress: onProgress);
    await _write(file, b);
    return b;
  }

  // Через временное имя: оборванная запись не останется в кэше битым файлом.
  static Future<void> _write(File file, Uint8List b) async {
    try {
      await file.parent.create(recursive: true);
      await (await File('${file.path}.part').writeAsBytes(b, flush: true)).rename(file.path);
    } on FileSystemException {
      // Нет места — просто скачаем ещё раз.
    }
  }

  /// Запись для проигрывателя: ссылка в вебе, путь к файлу на устройстве. Зашифрованная — сами байты, минуя диск.
  static Future<Object> audio(String id) async {
    if (keys.containsKey(id) || local.containsKey('/files/$id')) return bytes('/files/$id');
    if (kIsWeb) return fileUrl(id);
    final file = await _file('/files/$id.m4a');
    if (!await file.exists()) await _write(file, await Api.download('/files/$id', query: const {'inline': '1'}));
    return file.path;
  }

  /// Скачать и спросить, куда сохранить. false — человек передумал.
  static Future<bool> save(String id, String name, {void Function(double)? onProgress}) async {
    final b = await bytes('/files/$id', onProgress: onProgress);
    return await FilePicker.saveFile(fileName: name, bytes: b) != null || kIsWeb;
  }

  /// Открытые копии с прошлых запусков: записи голосовых и выбранные файлы. Неотправленные лежат отдельно, зашифрованными.
  static Future<void> dropLeftovers() async {
    if (kIsWeb) return;
    try {
      await for (final f in (await getTemporaryDirectory()).list()) {
        final name = f.path.split(Platform.pathSeparator).last;
        if (name.startsWith('voice-') || name == 'file_picker') await f.delete(recursive: true);
      }
    } catch (_) {
      // Не стёрлось — в следующий раз.
    }
  }

  /// Стереть кэш: кнопкой в настройках и при выходе, чтобы файлов аккаунта на устройстве не осталось.
  static Future<void> clear() async {
    local.clear();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    if (kIsWeb) return;
    try {
      // Вся временная папка: кроме скачанного, там свои записи голосовых и копии выбранных файлов.
      await for (final f in (await getTemporaryDirectory()).list()) {
        await f.delete(recursive: true).catchError((_) => f);
      }
    } catch (_) {
      // Папки нет — и стирать нечего.
    }
  }
}

/// Картинка с сервера. Пока связи нет, ждёт её и догружается сама.
@immutable
class RemoteImage extends ImageProvider<RemoteImage> {
  const RemoteImage(this.path);

  final String path;

  @override
  Future<RemoteImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(RemoteImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1, debugLabel: path);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    for (var wait = 2; ; wait = math.min(wait * 2, 30)) {
      try {
        return await decode(await ui.ImmutableBuffer.fromUint8List(await Media.bytes(path)));
      } on ApiError catch (e) {
        if (e.status != 0 && e.status != 429) rethrow;
        await Future<void>.delayed(Duration(seconds: wait));
      }
    }
  }

  @override
  bool operator ==(Object other) => other is RemoteImage && other.path == path;
  @override
  int get hashCode => path.hashCode;
}

/// UUID v4: номер сообщения, который придумывает отправитель. По нему сервер узнаёт повтор.
String newId() {
  final r = math.Random.secure(), b = List.generate(16, (_) => r.nextInt(256));
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Размер снимка и его крошечная копия для сервера; null — это не картинка.
Future<Map<String, Object>?> photoMeta(Uint8List bytes) async {
  try {
    final full = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    final w = full.width, h = full.height;
    final png = await _draw(full, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), 24, math.max(1, 24 * h ~/ w).clamp(1, 48));
    final thumb = 'data:image/png;base64,${base64Encode(png)}';
    return {'width': w, 'height': h, if (thumb.length <= 4000) 'thumb': thumb};
  } catch (_) {
    return null;
  }
}

/// Аватарка: середина снимка квадратом 512 × 512.
/// ponytail: всегда середина; выбор кадра пальцем — если окажется мало.
Future<Uint8List> squareAvatar(Uint8List bytes) async {
  final image = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
  final side = math.min(image.width, image.height).toDouble();
  return _draw(image, Rect.fromLTWH((image.width - side) / 2, (image.height - side) / 2, side, side), 512, 512);
}

Future<Uint8List> _draw(ui.Image image, Rect from, int w, int h) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(image, from, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.medium);
  final out = await recorder.endRecording().toImage(w, h);
  final png = await out.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  out.dispose();
  return png!.buffer.asUint8List();
}

/// JPEG без описания съёмки: координаты места и модель телефона собеседнику не уходят. Остаётся только поворот кадра.
Uint8List withoutPlace(Uint8List b) {
  if (b.length < 4 || b[0] != 0xff || b[1] != 0xd8) return b;
  final out = BytesBuilder()..add([0xff, 0xd8]);
  var turn = 1, i = 2;
  final rest = BytesBuilder();
  while (i + 4 <= b.length && b[i] == 0xff && b[i + 1] != 0xda) {
    final end = i + 2 + (b[i + 2] << 8 | b[i + 3]);
    if (end > b.length) return b;
    // APP1 — Exif и XMP, APP13 — подписи редакторов.
    if (b[i + 1] == 0xe1) {
      turn = _orientation(Uint8List.sublistView(b, i + 4, end)) ?? turn;
    } else if (b[i + 1] != 0xed) {
      rest.add(Uint8List.sublistView(b, i, end));
    }
    i = end;
  }
  if (turn != 1) {
    out.add([0xff, 0xe1, 0, 34, ...ascii.encode('Exif'), 0, 0, ...ascii.encode('MM'), 0, 42, 0, 0, 0, 8, 0, 1, 1, 0x12, 0, 3, 0, 0, 0, 1, 0, turn, 0, 0, 0, 0, 0, 0]);
  }
  return (out..add(rest.takeBytes())..add(Uint8List.sublistView(b, i))).takeBytes();
}

int? _orientation(Uint8List exif) {
  if (exif.length < 14 || String.fromCharCodes(exif, 0, 4) != 'Exif') return null;
  final d = ByteData.sublistView(exif, 6), e = d.getUint16(0) == 0x4949 ? Endian.little : Endian.big;
  try {
    final ifd = d.getUint32(4, e);
    for (var n = d.getUint16(ifd, e), k = 0; k < n; k++) {
      final at = ifd + 2 + 12 * k;
      if (d.getUint16(at, e) != 0x112) continue;
      final v = d.getUint16(at + 8, e);
      return v >= 1 && v <= 8 ? v : null;
    }
  } on RangeError {
    // Битое описание — просто без поворота.
  }
  return null;
}
