import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'appearance.dart';
import 'icons.dart';
import 'prefs.dart';
import 'theme.dart';

/// Фоны ленты чата. Узоры рисуются цветом акцента поверх фона темы, поэтому подходят к любой теме и цвету.
abstract final class Wallpaper {
  static const ids = ['none', 'doodles', 'dots', 'waves', 'aurora', 'photo'];
  static const names = {'none': 'Без фона', 'doodles': 'Каракули', 'dots': 'Горошек', 'waves': 'Волны', 'aurora': 'Сияние', 'photo': 'Своё фото'};

  /// В вебе фото некуда сохранить между запусками — там его нет в выборе.
  static List<String> get choices => kIsWeb ? ids.where((id) => id != 'photo').toList() : ids;

  /// Системный выбор снимка; копия ложится в папку приложения, старая удаляется.
  static Future<bool> pickPhoto() async {
    final picked = await FilePicker.pickFiles(type: FileType.image);
    if (picked.isEmpty) return false;
    final bytes = await picked.first.readAsBytes();
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/chat_bg_${DateTime.now().millisecondsSinceEpoch}.img');
    await file.writeAsBytes(bytes);
    final old = Prefs.i.get<String>('chat_bg_photo');
    if (old.isNotEmpty) File(old).delete().ignore();
    Prefs.i.set('chat_bg_photo', file.path);
    Prefs.i.set('chat_bg', 'photo');
    return true;
  }
}

/// Фон ленты по настройке; смена фона — плавная.
class ChatBackdrop extends StatelessWidget {
  const ChatBackdrop({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final id = Prefs.i.get<String>('chat_bg'), photo = Prefs.i.get<String>('chat_bg_photo');
          return AnimatedSwitcher(
            duration: Motion.ms(320),
            layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: Backdrop(id, photo: photo, key: ValueKey('$id$photo')),
          );
        },
      );
}

/// Один фон [id] на всю отведённую площадь — и в чате, и в плитке выбора.
class Backdrop extends StatelessWidget {
  const Backdrop(this.id, {super.key, this.photo = '', this.scale = 1});

  final String id, photo;

  /// Плитки выбора рисуют тот же узор мельче.
  final double scale;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, dark = p.brightness == Brightness.dark;
    final ink = p.acc.withValues(alpha: dark ? .16 : .13);
    return RepaintBoundary(
      child: switch (id) {
        'doodles' || 'dots' || 'waves' => CustomPaint(painter: _Pattern(id, ink, scale), child: const SizedBox.expand()),
        'aurora' => DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-.9, -1),
                radius: 1.4,
                colors: [p.acc.withValues(alpha: dark ? .30 : .20), p.acc.withValues(alpha: 0)],
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(1, 1),
                  radius: 1.3,
                  colors: [HSLColor.fromColor(p.acc).withHue((HSLColor.fromColor(p.acc).hue + 50) % 360).toColor().withValues(alpha: dark ? .26 : .18), p.acc.withValues(alpha: 0)],
                ),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        'photo' when photo.isNotEmpty && !kIsWeb => Stack(fit: StackFit.expand, children: [
            Image.file(
              File(photo),
              fit: BoxFit.cover,
              cacheWidth: (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context) * scale).round(),
              errorBuilder: (_, _, _) => const SizedBox(),
            ),
            // Пузыри и подписи читаются поверх любого снимка.
            ColoredBox(color: p.bg.withValues(alpha: dark ? .45 : .2)),
          ]),
        _ => const SizedBox.expand(),
      },
    );
  }
}

class _Pattern extends CustomPainter {
  _Pattern(this.id, this.color, this.scale);

  final String id;
  final Color color;
  final double scale;

  static final _doodles = [Ic.chats, Ic.smile, Ic.mic, Ic.image, Ic.bookmark, Ic.at, Ic.play, Ic.bell, Ic.palette, Ic.send, Ic.pin, Ic.lock];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (id) {
      case 'doodles':
        // Сетка ячеек со сдвигом через ряд; в каждой — иконка, поворот и смещение заданы номером ячейки, узор не «плывёт» между кадрами.
        final cell = 62 * scale;
        for (var row = 0; row * cell < size.height + cell; row++) {
          for (var col = -1; col * cell < size.width + cell; col++) {
            final seed = (row * 7919 + col * 104729) & 0x7fffffff, rnd = math.Random(seed);
            canvas.save();
            canvas.translate(col * cell + (row.isOdd ? cell / 2 : 0) + rnd.nextDouble() * 10 * scale, row * cell + rnd.nextDouble() * 10 * scale);
            canvas.rotate((rnd.nextDouble() - .5) * .9);
            canvas.scale(scale * (.85 + rnd.nextDouble() * .3));
            canvas.translate(-12, -12);
            canvas.drawPath(svgPath(_doodles[seed % _doodles.length]), paint);
            canvas.restore();
          }
        }
      case 'dots':
        final step = 22 * scale, fill = Paint()..color = color;
        for (var row = 0; row * step < size.height + step; row++) {
          for (var x = row.isOdd ? step / 2 : 0.0; x < size.width + step; x += step) {
            canvas.drawCircle(Offset(x, row * step), 2.6 * scale, fill);
          }
        }
      case 'waves':
        final step = 26 * scale, amp = 6 * scale, len = 56 * scale;
        for (var y = 0.0; y < size.height + step; y += step) {
          final path = Path()..moveTo(-len, y);
          for (var x = -len; x < size.width + len; x += len) {
            path.relativeQuadraticBezierTo(len / 4, -amp * 2, len / 2, 0);
            path.relativeQuadraticBezierTo(len / 4, amp * 2, len / 2, 0);
          }
          canvas.drawPath(path, paint);
        }
    }
  }

  @override
  bool shouldRepaint(_Pattern old) => old.id != id || old.color != color || old.scale != scale;
}
