import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/looks.dart';
import '../models/project.dart';
import '../services/media_library.dart';
import 'editor_controller.dart';
import 'text_overlay.dart';

/// The frame of the finished video at the playhead: the clip with its filter and
/// transition, and the texts. Texts can be dragged, and pinched to change their size.
class Preview extends StatefulWidget {
  const Preview({super.key, required this.controller});

  final EditorController controller;

  @override
  State<Preview> createState() => _PreviewState();
}

class _PreviewState extends State<Preview> {
  EditorController get c => widget.controller;

  TextItem? _dragged;
  double _sizeBefore = 1;

  TextOverlayPainter get _painter =>
      TextOverlayPainter(texts: c.visibleTexts, captions: c.visibleCaptions, selectedId: c.isPlaying ? null : c.selectedId);

  (TextItem, Rect)? _textAt(Offset point, Size size) {
    for (final hit in _painter.rects(size).reversed) {
      if (hit.$2.inflate(10).contains(point)) return hit;
    }
    return null;
  }

  void _start(ScaleStartDetails d, Size size) {
    final hit = _textAt(d.localFocalPoint, size);
    if (hit == null || !c.project.texts.contains(hit.$1)) return;
    final (item, rect) = hit;
    _dragged = item;
    _sizeBefore = item.size;
    c.selectedId = item.id;
    c.live(() {
      item.x = rect.center.dx / size.width;
      item.y = rect.center.dy / size.height;
    });
  }

  void _update(ScaleUpdateDetails d, Size size) {
    final item = _dragged;
    if (item == null) return;
    c.live(() {
      item.x = (item.x! + d.focalPointDelta.dx / size.width).clamp(0.05, 0.95).toDouble();
      item.y = (item.y! + d.focalPointDelta.dy / size.height).clamp(0.03, 0.97).toDouble();
      if (d.pointerCount > 1) item.size = (_sizeBefore * d.scale).clamp(TextItem.minSize, TextItem.maxSize).toDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: c.frameAspect,
      child: LayoutBuilder(builder: (context, constraints) {
        final size = constraints.biggest;
        final (kind, amount) = c.transitionNow;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final hit = _textAt(d.localPosition, size);
            if (hit == null) {
              c.togglePlay();
            } else {
              c.pause();
              c.select(hit.$1.id);
            }
          },
          onScaleStart: (d) => _start(d, size),
          onScaleUpdate: (d) => _update(d, size),
          onScaleEnd: (_) {
            if (_dragged == null) return;
            _dragged = null;
            c.endLive();
          },
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                Transform.scale(
                  scale: kind == ClipTransition.zoom ? TransitionSpan.zoomScale(amount) : 1,
                  child: _picture(),
                ),
                if (kind == ClipTransition.fade) ColoredBox(color: Colors.black.withValues(alpha: amount)),
                if (kind == ClipTransition.flash) ColoredBox(color: Colors.white.withValues(alpha: amount)),
                CustomPaint(painter: _painter),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _picture() {
    final clip = c.activeClip;
    if (clip == null) return const SizedBox.shrink();
    final video = c.activeVideo;
    if (!clip.isImage && video == null) return const SizedBox.shrink();

    Widget picture = FittedBox(
      fit: c.project.fill ? BoxFit.cover : BoxFit.contain,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: 1000 * c.aspectOf(clip),
        height: 1000,
        child: clip.isImage
            ? Image.file(File(MediaLibrary.pathFor(clip.fileName)), fit: BoxFit.fill, gaplessPlayback: true)
            : VideoPlayer(video!),
      ),
    );
    if (clip.look != Look.none) {
      picture = ColorFiltered(colorFilter: ColorFilter.matrix(clip.look.flutterMatrix), child: picture);
    }
    return picture;
  }
}
