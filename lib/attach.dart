import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'icons.dart';
import 'theme.dart';
import 'widgets.dart';

typedef FileInfo = ({String name, String size});

/// Что выбрали в шторке: фото (номер заглушки или байты снимка) или файл.
typedef Attachment = ({List<Object>? photos, FileInfo? file});

/// 2 КБ, 1,2 МБ — как в Проводнике, с запятой.
String formatSize(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} КБ';
  final mb = bytes / 1024 / 1024;
  return '${mb < 10 ? mb.toStringAsFixed(1).replaceAll('.', ',') : mb.round()} МБ';
}

// ponytail: «недавние снимки» в шторке — нарисованные градиенты; настоящие берутся кнопкой «С устройства» (системный выбор файлов).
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

/// Снимок: байты настоящего фото или заглушка — градиент и мягкое «солнце», у каждого номера свои.
class Photo extends StatelessWidget {
  const Photo(this.src, {super.key});

  final Object src;

  @override
  Widget build(BuildContext context) {
    final s = src;
    if (s is Uint8List) return Image.memory(s, fit: BoxFit.cover, cacheWidth: 720, gaplessPlayback: true);
    final seed = s as int, g = _gradients[seed % _gradients.length], r = math.Random(seed);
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
    Widget tile(Object s) => ClipRRect(borderRadius: BorderRadius.circular(4), child: Photo(s));
    if (photos.length == 1) return SizedBox(width: w, height: 176, child: tile(photos[0]));
    return SizedBox(
      width: w,
      child: Wrap(spacing: gap, runSpacing: gap, children: [
        for (final (i, s) in photos.indexed)
          i == 0 && photos.length.isOdd
              ? SizedBox(width: w, height: 150, child: tile(s))
              : SizedBox(width: (w - gap) / 2, height: photos.length == 2 ? 140 : (w - gap) / 2, child: tile(s)),
      ]),
    );
  }
}

class FileBody extends StatelessWidget {
  const FileBody(this.file, {super.key, required this.out});

  final FileInfo file;
  final bool out;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, fg = out ? p.onAcc : p.text;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: out ? p.onAcc : p.acc, shape: BoxShape.circle),
        child: Icon24(Ic.file, size: 20, color: out ? p.acc : p.onAcc),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: fg)),
          Text(file.size, style: TextStyle(fontSize: 13, color: fg.withValues(alpha: .62))),
        ]),
      ),
    ]);
  }
}

/// Шторка по скрепке: галерея с выбором нескольких снимков или недавние файлы.
Future<Attachment?> showAttach(BuildContext context) {
  final p = context.pal;
  return showModalBottomSheet<Attachment>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: p.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const FractionallySizedBox(heightFactor: .7, child: _Attach()),
  );
}

class _Attach extends StatefulWidget {
  const _Attach();

  @override
  State<_Attach> createState() => _AttachState();
}

class _AttachState extends State<_Attach> {
  int _tab = 0;
  final _picked = <int>[];

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(children: [
      const SizedBox(height: 8),
      Container(width: 36, height: 4, decoration: BoxDecoration(color: p.line2, borderRadius: BorderRadius.circular(2))),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Segmented(labels: const ['Галерея', 'Файл'], index: _tab, onChanged: (i, _) => setState(() => _tab = i)),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          child: _tab == 0 ? _gallery(p) : _files(p),
        ),
      ),
      // Кнопка отправки выезжает снизу, когда что-то выбрано.
      AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Motion.screen,
        child: _tab == 0 && _picked.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Pill(
                  'Отправить ${_picked.length}',
                  primary: true,
                  onTap: () => Navigator.of(context).pop<Attachment>((photos: [..._picked], file: null)),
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
      if (mounted) Navigator.of(context).pop<Attachment>((photos: bytes, file: null));
    } else {
      final f = picked.first, size = await f.length();
      if (mounted) Navigator.of(context).pop<Attachment>((photos: null, file: (name: f.name, size: size == null ? '' : formatSize(size))));
    }
  }

  Widget _gallery(Palette p) => GridView.builder(
        key: const ValueKey('gallery'),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 2, crossAxisSpacing: 2),
        itemCount: 25,
        itemBuilder: (_, cell) {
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
          final i = cell - 1;
          final n = _picked.indexOf(i) + 1;
          return Semantics(
            button: true,
            selected: n > 0,
            label: 'Снимок ${i + 1}',
            child: GestureDetector(
              onTap: () => setState(() => n > 0 ? _picked.remove(i) : _picked.add(i)),
              child: Stack(fit: StackFit.expand, children: [
                AnimatedScale(
                  scale: n > 0 ? .88 : 1,
                  duration: const Duration(milliseconds: 260),
                  curve: Motion.pop,
                  child: ClipRRect(borderRadius: BorderRadius.circular(n > 0 ? 10 : 0), child: Photo(i)),
                ),
                // Номер выбора — порядок, в котором снимки уйдут.
                Positioned(
                  top: 6,
                  right: 6,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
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

  Widget _files(Palette p) => ListView(key: const ValueKey('files'), children: [
        InkWell(
          onTap: () => _device(photos: false),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.acc.withValues(alpha: .14), shape: BoxShape.circle),
                child: Icon24(Ic.file, size: 20, color: p.acc),
              ),
              const SizedBox(width: 10),
              Text('Выбрать на устройстве', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.acc)),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 16, 6),
          child: Text('Недавние файлы', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text2)),
        ),
        for (final f in demoFiles)
          InkWell(
            onTap: () => Navigator.of(context).pop<Attachment>((photos: null, file: f)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), child: Align(alignment: Alignment.centerLeft, child: FileBody(f, out: false))),
          ),
      ]);
}
