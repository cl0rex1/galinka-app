import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import 'api.dart';
import 'appearance.dart';
import 'icons.dart';
import 'live.dart';
import 'media.dart';
import 'theme.dart';
import 'viewer.dart';
import 'widgets.dart';

typedef FileInfo = ({String name, String size});

/// Что выбрали в шторке: фото (номер заглушки или байты снимка) или файл; [source] — сам файл, у демо его нет.
typedef Attachment = ({List<Object>? photos, FileInfo? file, PlatformFile? source});

/// 2 КБ, 1,2 МБ — как в Проводнике, с запятой.
String formatSize(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} КБ';
  final mb = bytes / 1024 / 1024;
  return '${mb < 10 ? mb.toStringAsFixed(1).replaceAll('.', ',') : mb.round()} МБ';
}

// На iPhone и Android шторка показывает настоящую галерею; в вебе и на компьютере — нарисованные градиенты и кнопку «С устройства».
const _gradients = [
  [0xFFFFB199, 0xFFFF0844], [0xFF84FAB0, 0xFF8FD3F4], [0xFFA18CD1, 0xFFFBC2EB], [0xFFF6D365, 0xFFFDA085], //
  [0xFF30CFD0, 0xFF330867], [0xFF5EE7DF, 0xFFB490CA], [0xFFD4FC79, 0xFF96E6A1], [0xFF0F2027, 0xFF2C5364],
  [0xFFFF9A9E, 0xFFFECFEF], [0xFF667EEA, 0xFF764BA2], [0xFF43E97B, 0xFF38F9D7], [0xFFFA709A, 0xFFFEE140],
];

const demoFiles = <FileInfo>[
  (name: 'Смета дача.pdf', size: '1,2 МБ'),
  (name: 'Маршрут.gpx', size: '84 КБ'),
  (name: 'Фото с ДР.zip', size: '48 МБ'),
  (name: 'Список покупок.txt', size: '2 КБ'),
];

/// Снимок: фото с сервера, байты настоящего фото или заглушка — градиент и мягкое «солнце», у каждого номера свои.
class Photo extends StatelessWidget {
  const Photo(this.src, {super.key});

  final Object src;

  @override
  Widget build(BuildContext context) {
    final s = src;
    // Один и тот же Image для своих байтов и для сервера: когда фото уходит, кадр не мигает.
    if (s is! int) {
      return Image(
        image: ResizeImage(s is RemotePhoto ? s.image : MemoryImage(s as Uint8List), width: 720),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => ColoredBox(color: context.pal.line, child: Center(child: Icon24(Ic.image, color: context.pal.text2))),
        frameBuilder: (_, child, frame, now) => now || frame != null
            ? child
            : s is RemotePhoto && s.thumb != null
            ? Image.memory(s.thumb!, fit: BoxFit.cover, filterQuality: FilterQuality.medium, gaplessPlayback: true)
            : ColoredBox(color: context.pal.line),
      );
    }
    final seed = s, g = _gradients[seed % _gradients.length], r = math.Random(seed);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(r.nextDouble() * 2 - 1, -1),
          end: Alignment(r.nextDouble() * 2 - 1, 1),
          colors: [Color(g[0]), Color(g[1])],
        ),
      ),
      child: Align(
        alignment: Alignment(r.nextDouble() * 1.4 - .7, r.nextDouble() * 1.2 - .8),
        child: FractionallySizedBox(
          widthFactor: .3 + r.nextDouble() * .2,
          child: AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Colors.white.withValues(alpha: .75), Colors.white.withValues(alpha: 0)]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Фото в пузыре: одно — широкое, два — рядом, больше — сеткой по два; при нечётном числе первое во всю ширину.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid(this.photos, {super.key});

  final List<Object> photos;

  @override
  Widget build(BuildContext context) {
    const w = 236.0, gap = 2.0;
    // Касание открывает просмотр на весь экран.
    Widget tile(int i) => PhotoTile(photos, i);
    if (photos.length == 1) return SizedBox(width: w, height: 176, child: tile(0));
    return SizedBox(
      width: w,
      child: Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < photos.length; i++)
          i == 0 && photos.length.isOdd
              ? SizedBox(width: w, height: 150, child: tile(i))
              : SizedBox(width: (w - gap) / 2, height: photos.length == 2 ? 140 : (w - gap) / 2, child: tile(i)),
      ]),
    );
  }
}

/// Кольцо загрузки с крестиком: касание отменяет.
class LoadRing extends StatelessWidget {
  const LoadRing(this.value, {super.key, required this.color, required this.back, this.onCancel, this.size = 42});

  final double value, size;
  final Color color, back;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: onCancel != null,
        label: onCancel == null ? 'Загрузка' : 'Отменить отправку',
        value: '${(value * 100).round()} %',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onCancel,
          child: Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: back, shape: BoxShape.circle),
            child: Stack(fit: StackFit.expand, children: [
              // Первые проценты видны сразу: пустое кольцо похоже на зависшее.
              TweenAnimationBuilder<double>(
                tween: Tween(end: math.max(.04, value)),
                duration: Motion.medium,
                builder: (_, v, _) => CircularProgressIndicator(value: v, strokeWidth: 2.4, color: color, strokeCap: StrokeCap.round),
              ),
              Center(child: Icon24(onCancel == null ? Ic.download : Ic.close, size: 18, color: color)),
            ]),
          ),
        ),
      );
}

/// Кольцо отправки сообщения [nonce]; пусто, если отправлять нечего.
class SendRing extends StatelessWidget {
  const SendRing(this.nonce, {super.key, required this.color, required this.back, this.size = 42});

  final String? nonce;
  final Color color, back;
  final double size;

  @override
  Widget build(BuildContext context) {
    final live = Live.i, progress = live?.progress[nonce];
    if (progress == null) return const SizedBox();
    return ValueListenableBuilder(
      valueListenable: progress,
      builder: (_, v, _) => LoadRing(v, color: color, back: back, size: size, onCancel: () => live!.cancel(nonce!)),
    );
  }
}

/// Скачать и сохранить, сказав, чем кончилось.
Future<void> saveRemote(BuildContext context, String id, String name, {void Function(double)? onProgress}) async {
  String? said;
  var icon = Ic.check;
  try {
    if (await Media.save(id, name, onProgress: onProgress)) said = 'Сохранено';
  } on ApiError catch (e) {
    (said, icon) = (e.message, Ic.info);
  } catch (_) {
    (said, icon) = ('Не получилось сохранить файл', Ic.info);
  }
  if (said != null && context.mounted) showToast(context, said, icon: icon, bottom: 76);
}

/// Файл: касание скачивает его и спрашивает, куда сохранить. [sending] — nonce файла, который ещё уходит.
class FileBody extends StatefulWidget {
  const FileBody(this.file, {super.key, required this.out, this.remote, this.sending});

  final FileInfo file;
  final bool out;
  final RemoteFile? remote;
  final String? sending;

  @override
  State<FileBody> createState() => _FileBodyState();
}

class _FileBodyState extends State<FileBody> {
  double? _got;

  Future<void> _download() async {
    if (_got != null) return;
    setState(() => _got = 0);
    final f = widget.remote!;
    await saveRemote(context, f.id, f.name, onProgress: (v) => mounted ? setState(() => _got = v) : null);
    if (mounted) setState(() => _got = null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, out = widget.out, file = widget.file, fg = out ? p.onAcc : p.text;
    final back = out ? p.onAcc : p.acc, front = out ? p.acc : p.onAcc;
    final Widget icon = _got != null
        ? LoadRing(_got!, color: front, back: back)
        : widget.sending != null
        ? SendRing(widget.sending, color: front, back: back)
        : Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: back, shape: BoxShape.circle),
            child: Icon24(widget.remote == null ? Ic.file : Ic.download, size: 20, color: front),
          );
    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      icon,
      const SizedBox(width: 10),
      Flexible(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: fg)),
          Text(file.size, style: TextStyle(fontSize: 13, color: fg.withValues(alpha: .62))),
        ]),
      ),
    ]);
    return widget.remote == null
        ? row
        : Semantics(button: true, label: 'Скачать', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _download, child: row));
  }
}

/// Шторка по скрепке: галерея с выбором нескольких снимков или недавние файлы.
Future<Attachment?> showAttach(BuildContext context) {
  return showGlassSheet<Attachment>(context, scroll: true, safe: true, builder: (_) => _plain ? const _Attach() : const FractionallySizedBox(heightFactor: .7, child: _Attach()),
  );
}

class _Attach extends StatefulWidget {
  const _Attach();

  @override
  State<_Attach> createState() => _AttachState();
}

/// Галерея телефона есть только на iOS и Android.
bool get _phone => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

/// В вебе и на компьютере галереи нет: после входа — две строки вместо нарисованных снимков.
bool get _plain => Live.i != null && !_phone;

class _AttachState extends State<_Attach> {
  int _tab = 0;

  /// Снимки в сетке: номера заглушек или фото из галереи телефона.
  List<Object> _items = _phone ? const [] : List.generate(24, (i) => i);
  final _picked = <Object>[];

  /// Галерея телефона: null — ещё спрашиваем, false — доступа нет.
  bool? _access = _phone ? null : true;

  /// iOS «Выбранные фото»: видна только часть галереи, можно добавить ещё.
  bool _limited = false;

  /// Галерея подгружается порциями по мере прокрутки: тысячи снимков не читаются разом.
  static const _page = 120;
  AssetPathEntity? _album;
  bool _end = true, _paging = false;

  /// Вернулись из настроек — доступ мог появиться или пропасть.
  AppLifecycleListener? _life;

  @override
  void initState() {
    super.initState();
    if (_phone) {
      // При возврате только проверяем доступ, а не спрашиваем снова: на Android окно запроса само
      // ставит приложение на паузу, и после отказа запрос повторялся бы по кругу.
      _life = AppLifecycleListener(onResume: () => _access != null ? _load(ask: false) : null);
      _load();
    }
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }

  Future<void> _load({bool ask = true}) async {
    try {
      final state = ask
          ? await PhotoManager.requestPermissionExtend()
          : await PhotoManager.getPermissionState(requestOption: const PermissionRequestOption());
      if (!state.hasAccess) {
        return mounted
            ? setState(() {
                _access = false;
                _items = const [];
                _picked.clear();
              })
            : null;
      }
      final all = await PhotoManager.getAssetPathList(onlyAll: true, type: RequestType.image);
      // Перечитываем столько, сколько уже было видно: выбор из дальних порций не теряется.
      final want = math.max(_page, _items.length);
      final assets = all.isEmpty ? <AssetEntity>[] : await all.first.getAssetListRange(start: 0, end: want);
      if (!mounted) return;
      setState(() {
        _access = true;
        _album = all.firstOrNull;
        _end = assets.length < want;
        _limited = state == PermissionState.limited;
        _items = assets;
        _picked.retainWhere(assets.contains); // снимок, к которому закрыли доступ, не отправится
      });
    } catch (_) {
      if (mounted) setState(() => _access = false);
    }
  }

  Future<void> _more() async {
    if (_end || _paging || _album == null) return;
    _paging = true;
    try {
      final start = _items.length, next = await _album!.getAssetListRange(start: start, end: start + _page);
      if (!mounted || _items.length != start) return; // пока читали, галерею перечитали
      setState(() {
        _items = [..._items, ...next];
        _end = next.length < _page;
      });
    } catch (_) {
      _end = true;
    } finally {
      _paging = false;
    }
  }

  /// Выбранное — в байты: фото из галереи уходят JPEG до 1440 px (HEIC так тоже читается).
  Future<void> _sendPicked() async {
    final photos = <Object>[
      for (final s in _picked)
        if (s is AssetEntity) ?await s.thumbnailDataWithSize(const ThumbnailSize.square(1440), quality: 88) else s,
    ];
    if (mounted && photos.isNotEmpty) Navigator.of(context).pop<Attachment>((photos: photos, file: null, source: null));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (_plain) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _row(p, Ic.image, 'Фото', () => _device(photos: true)),
            _row(p, Ic.file, 'Файл', () => _device(photos: false)),
          ]),
        ),
      );
    }
    return Column(children: [
      const SizedBox(height: 8),
      Container(width: 36, height: 4, decoration: BoxDecoration(color: p.line2, borderRadius: BorderRadius.circular(2))),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Segmented(labels: const ['Галерея', 'Файл'], index: _tab, onChanged: (i, _) => setState(() => _tab = i)),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: Motion.short,
          child: _tab == 0 ? _gallery(p) : _files(p),
        ),
      ),
      // Кнопка отправки выезжает снизу, когда что-то выбрано.
      AnimatedSize(
        duration: Motion.medium,
        curve: Motion.screen,
        child: _tab == 0 && _picked.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Pill(
                  'Отправить ${_picked.length}',
                  primary: true,
                  onTap: _sendPicked,
                ),
              )
            : const SizedBox(width: double.infinity),
      ),
    ]);
  }

  /// Системный выбор: снимки уходят сразу, файл — один.
  Future<void> _device({required bool photos}) async {
    final picked = photos ? await FilePicker.pickFiles(type: FileType.image) : [?await FilePicker.pickFile()];
    if (picked.isEmpty || !mounted) return;
    if (photos) {
      final bytes = [for (final f in picked) await f.readAsBytes()];
      if (mounted) Navigator.of(context).pop<Attachment>((photos: bytes, file: null, source: null));
    } else {
      final f = picked.first, size = await f.length();
      if (mounted) Navigator.of(context).pop<Attachment>((photos: null, file: (name: f.name, size: size == null ? '' : formatSize(size)), source: f));
    }
  }

  Widget _gallery(Palette p) => GridView.builder(
        key: const ValueKey('gallery'),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 2, crossAxisSpacing: 2),
        itemCount: _items.length + (_access == false || _limited ? 2 : 1),
        itemBuilder: (_, cell) {
          if (cell == 1 && (_access == false || _limited)) {
            return Material(
              color: p.bubbleIn,
              child: InkWell(
                onTap: _limited ? () => PhotoManager.presentLimited().then((_) => _load(ask: false)) : PhotoManager.openSetting,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon24(_limited ? Ic.plus : Ic.lock, color: p.acc),
                    const SizedBox(height: 6),
                    Text(_limited ? 'Выбрать ещё фото' : 'Открыть доступ к фото', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text)),
                  ]),
                ),
              ),
            );
          }
          if (cell == 0) {
            return Material(
              color: p.bubbleIn,
              child: InkWell(
                onTap: () => _device(photos: true),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon24(Ic.image, color: p.acc),
                  const SizedBox(height: 6),
                  Text('С устройства', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text)),
                ]),
              ),
            );
          }
          final i = cell - (_access == false || _limited ? 2 : 1), item = _items[i];
          if (i > _items.length - 40) _more();
          final n = _picked.indexOf(item) + 1;
          return Semantics(
            button: true,
            selected: n > 0,
            label: 'Снимок ${i + 1}',
            child: GestureDetector(
              onTap: () => setState(() => n > 0 ? _picked.remove(item) : _picked.add(item)),
              child: Stack(fit: StackFit.expand, children: [
                AnimatedScale(
                  scale: n > 0 ? .88 : 1,
                  duration: Motion.medium,
                  curve: Motion.pop,
                  child: ClipRRect(borderRadius: BorderRadius.circular(n > 0 ? 10 : 0), child: item is AssetEntity ? _Thumb(item) : Photo(item)),
                ),
                // Номер выбора — порядок, в котором снимки уйдут.
                Positioned(
                  top: 6,
                  right: 6,
                  child: AnimatedContainer(
                    duration: Motion.short,
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: n > 0 ? p.acc : Colors.black.withValues(alpha: .2),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: n > 0 ? Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.onAcc)) : null,
                  ),
                ),
              ]),
            ),
          );
        },
      );

  Widget _row(Palette p, String icon, String label, VoidCallback onTap) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.acc.withValues(alpha: .14), shape: BoxShape.circle),
                child: Icon24(icon, size: 20, color: p.acc),
              ),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.acc)),
            ]),
          ),
        ),
      );

  Widget _files(Palette p) => ListView(key: const ValueKey('files'), children: [
        _row(p, Ic.file, 'Выбрать на устройстве', () => _device(photos: false)),
        // ponytail: список недавних файлов нарисован; системный выбор и так открывается на недавних.
        if (Live.i == null) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 16, 6),
          child: Text('Недавние файлы', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
        ),
        for (final f in demoFiles)
          InkWell(
            onTap: () => Navigator.of(context).pop<Attachment>((photos: null, file: f, source: null)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), child: Align(alignment: Alignment.centerLeft, child: FileBody(f, out: false))),
          ),
        ],
      ]);
}

/// Превью снимка из галереи телефона.
class _Thumb extends StatefulWidget {
  const _Thumb(this.asset);

  final AssetEntity asset;

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  static final _cache = <String, Future<Uint8List?>>{};

  late final Future<Uint8List?> _bytes = () {
    final id = widget.asset.id, hit = _cache.remove(id) ?? widget.asset.thumbnailDataWithSize(const ThumbnailSize.square(300), quality: 85);
    _cache[id] = hit; // в конец: давно не виденные уходят первыми
    if (_cache.length > 400) _cache.remove(_cache.keys.first);
    return hit;
  }();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _bytes,
        builder: (_, s) => s.data == null ? ColoredBox(color: context.pal.bubbleIn) : Image.memory(s.data!, fit: BoxFit.cover, gaplessPlayback: true),
      );
}

/// Новая аватарка — своя или группы. Ответ — как получить снимок (null внутри — убрать фото); null — передумали.
Future<Future<Uint8List?> Function()?> pickAvatar(BuildContext context, {required bool has}) async {
  final what = has ? await choose(context, 'Фото', [('new', 'Выбрать другое'), ('drop', 'Убрать фото')], red: 'drop') : 'new';
  if (what == null) return null;
  if (what == 'drop') return () async => null;
  final f = await FilePicker.pickFile(type: FileType.image);
  return f == null ? null : () async => squareAvatar(await f.readAsBytes());
}
