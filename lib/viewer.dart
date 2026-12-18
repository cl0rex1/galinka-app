import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'attach.dart';
import 'icons.dart';
import 'media.dart';
import 'prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// Метка перелёта: тот же снимок в пузыре и в просмотре. Список сравнивается по ссылке — у каждого сообщения свой.
Object photoTag(List<Object> photos, int i) => (photos, i);

/// Миниатюра, которая открывает просмотр и улетает в него.
class PhotoTile extends StatelessWidget {
  const PhotoTile(this.photos, this.index, {super.key, this.radius = 4});

  final List<Object> photos;
  final int index;
  final double radius;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => openPhotos(context, photos, index),
        child: Hero(
          tag: photoTag(photos, index),
          // В полёте снимок плавно меняет обрезку квадрата на целый кадр.
          flightShuttleBuilder: (_, a, _, _, _) => AnimatedBuilder(
            animation: a,
            builder: (_, _) => ClipRRect(borderRadius: BorderRadius.circular(radius * (1 - a.value)), child: _Full(photos[index])),
          ),
          child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: Photo(photos[index])),
        ),
      );
}

Future<void> openPhotos(BuildContext context, List<Object> photos, int index) {
  Haptic.selectionClick();
  return Navigator.of(context).push(PageRouteBuilder(
    opaque: false,
    transitionDuration: Motion.long,
    reverseTransitionDuration: Motion.medium,
    // Фон чёрный в любой теме — значки строки состояния и полоски жестов светлые.
    pageBuilder: (_, _, _) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: Material(type: MaterialType.transparency, child: _Viewer(photos, index)),
    ),
  ));
}

/// Снимок целиком: настоящее фото — как есть, заглушка — кадр 4:3.
class _Full extends StatelessWidget {
  const _Full(this.src);
  final Object src;

  @override
  Widget build(BuildContext context) => src is! int
      ? Image(
          image: src is RemotePhoto ? (src as RemotePhoto).image : MemoryImage(src as Uint8List),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const Center(child: Text('Фото не загрузилось', style: TextStyle(fontSize: 15, color: Colors.white))),
          // Пока целый снимок раскрывается, виден тот, что уже показан в ленте.
          frameBuilder: (_, child, frame, now) => now || frame != null || src is! RemotePhoto
              ? child
              : Image(
                  image: ResizeImage((src as RemotePhoto).image, width: 720),
                  fit: BoxFit.contain,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (_, _, _) => const SizedBox(),
                ),
        )
      : Center(child: AspectRatio(aspectRatio: 4 / 3, child: Photo(src)));
}

/// Просмотр на весь экран: листание, щипок и двойное касание для увеличения, смахивание вверх или вниз закрывает.
class _Viewer extends StatefulWidget {
  const _Viewer(this.photos, this.index);
  final List<Object> photos;
  final int index;

  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> with SingleTickerProviderStateMixin {
  late final _pages = PageController(initialPage: widget.index);
  late int _i = widget.index;
  final _zoom = TransformationController();
  late final _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  Animation<Matrix4>? _zoomTo;
  Animation<double>? _dragTo;
  double _drag = 0;
  bool _chrome = true, _zoomed = false;
  Offset _tapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _settle.addListener(() {
      if (_zoomTo != null) _zoom.value = _zoomTo!.value;
      if (_dragTo != null) setState(() => _drag = _dragTo!.value);
    });
    _zoom.addListener(() {
      final z = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (z != _zoomed) setState(() => _zoomed = z);
    });
  }

  @override
  void dispose() {
    _settle.dispose();
    _zoom.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _animateZoom(Matrix4 to) {
    _dragTo = null;
    _zoomTo = Matrix4Tween(begin: _zoom.value, end: to).animate(CurvedAnimation(parent: _settle, curve: Motion.screen));
    _settle.forward(from: 0);
  }

  /// Двойное касание: приблизить в 2,5 раза к точке касания или вернуть целиком.
  void _doubleTap() {
    if (_zoomed) return _animateZoom(Matrix4.identity());
    const s = 2.5;
    _animateZoom(Matrix4.identity()
      ..translateByDouble(-_tapAt.dx * (s - 1), -_tapAt.dy * (s - 1), 0, 1)
      ..scaleByDouble(s, s, 1, 1));
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_drag.abs() > 110 || v.abs() > 900) {
      Navigator.of(context).pop();
      return;
    }
    _zoomTo = null;
    _dragTo = Tween(begin: _drag, end: 0.0).animate(CurvedAnimation(parent: _settle, curve: Motion.pop));
    _settle.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context)!.animation!, pad = MediaQuery.paddingOf(context);
    final fade = 1 - (_drag.abs() / 320).clamp(0.0, 1.0);
    return AnimatedBuilder(
      animation: route,
      builder: (context, child) {
        final open = Curves.easeOut.transform(route.value);
        return Stack(children: [
          Positioned.fill(child: ColoredBox(color: Colors.black.withValues(alpha: open * fade))),
          child!,
          // Сверху: закрыть и «2 из 5». Скрывается касанием и пока снимок тянут.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_chrome,
              child: AnimatedOpacity(
                opacity: _chrome && _drag == 0 ? open : 0,
                duration: Motion.fast,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x99000000), Color(0x00000000)]),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(4, pad.top + 4, 16, 24),
                    child: Row(children: [
                      TapIcon(tooltip: 'Закрыть', onPressed: () => Navigator.of(context).pop(), icon: const Icon24(Ic.close, color: Colors.white)),
                      const Spacer(),
                      if (widget.photos.length > 1)
                        Text('${_i + 1} из ${widget.photos.length}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white, fontFeatures: [ui.FontFeature.tabularFigures()])),
                      if (widget.photos[_i] case final RemotePhoto f)
                        TapIcon(tooltip: 'Сохранить', onPressed: () => saveRemote(context, f.id, f.name), icon: const Icon24(Ic.download, color: Colors.white)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]);
      },
      child: GestureDetector(
        onTap: () => setState(() => _chrome = !_chrome),
        onDoubleTapDown: (d) => _tapAt = d.localPosition,
        onDoubleTap: _doubleTap,
        onVerticalDragUpdate: _zoomed ? null : (d) => setState(() => _drag += d.delta.dy),
        onVerticalDragEnd: _zoomed ? null : _dragEnd,
        child: Transform.translate(
          offset: Offset(0, _drag),
          child: Transform.scale(
            scale: 1 - (_drag.abs() / 1600).clamp(0.0, .2),
            child: PageView.builder(
              controller: _pages,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
              itemCount: widget.photos.length,
              onPageChanged: (i) {
                _zoom.value = Matrix4.identity();
                setState(() => _i = i);
              },
              itemBuilder: (_, i) => InteractiveViewer(
                transformationController: i == _i ? _zoom : null,
                panEnabled: _zoomed,
                minScale: 1,
                maxScale: 4,
                child: SizedBox.expand(
                  child: Hero(tag: photoTag(widget.photos, i), child: _Full(widget.photos[i])),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
