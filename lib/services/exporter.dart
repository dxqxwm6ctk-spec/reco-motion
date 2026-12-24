import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../editor/text_overlay.dart';
import '../models/looks.dart';
import '../models/project.dart';
import 'media_library.dart';

/// A stretch of the timeline where the same texts are visible.
class OverlaySpan {
  const OverlaySpan({required this.start, required this.end, required this.texts, required this.captions});

  final double start;
  final double end;
  final List<TextItem> texts;
  final List<TextItem> captions;
}

class ExportCancelled implements Exception {
  const ExportCancelled();
}

/// The user did not allow the app to add videos to Photos (iPhone only).
class PhotosDenied implements Exception {
  const PhotosDenied();
}

/// Renders a project to one MP4 and saves it to the phone's gallery.
///
/// The video work is native: Media3 Transformer on Android, AVFoundation on iOS.
/// Texts are drawn here as transparent PNGs so Arabic looks the same as in the preview.
class Exporter {
  static const _channel = MethodChannel('recomotion/export');

  bool _cancelled = false;

  /// Splits the timeline at every point where a text appears or disappears.
  static List<OverlaySpan> overlaySpans(Project p) {
    final total = p.duration;
    final cuts = <double>{0, total};
    for (final t in [...p.texts, ...p.captions]) {
      cuts.add(t.start.clamp(0, total).toDouble());
      cuts.add((t.start + t.duration).clamp(0, total).toDouble());
    }
    final sorted = cuts.toList()..sort();
    final spans = <OverlaySpan>[];
    for (var i = 0; i + 1 < sorted.length; i++) {
      final start = sorted[i];
      final end = sorted[i + 1];
      final middle = (start + end) / 2;
      List<TextItem> visible(List<TextItem> items) =>
          [for (final t in items) if (t.isVisibleAt(middle) && t.text.trim().isNotEmpty) t];
      final texts = visible(p.texts);
      final captions = visible(p.captions);
      if (texts.isEmpty && captions.isEmpty) continue;
      spans.add(OverlaySpan(start: start, end: end, texts: texts, captions: captions));
    }
    return spans;
  }

  /// Output size: the short side is the resolution, the long side follows the
  /// frame shape. Both are even, because video encoders need that.
  static (int, int) outputSize(double aspect, String resolution) {
    final short = switch (resolution) { '720p' => 720, '2K' => 1440, '4K' => 2160, _ => 1080 };
    final ratio = aspect >= 1 ? aspect : 1 / aspect;
    final long = (short * ratio / 2).round() * 2;
    return aspect >= 1 ? (long, short) : (short, long);
  }

  /// Exports [project] and returns the file, which stays until the next export so it can
  /// be shared. [onProgress] gets values from 0 to 1.
  Future<String> run(
    Project project, {
    required double aspect,
    required String resolution,
    required void Function(double) onProgress,
  }) async {
    final (width, height) = outputSize(aspect, resolution);
    final temp = await getTemporaryDirectory();
    final dir = Directory('${temp.path}/export');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);

    Timer? timer;
    var saved = false;
    final output = '${dir.path}/RECO MOTION ${DateTime.now().millisecondsSinceEpoch}.mp4';
    try {
      final overlays = <Map<String, Object>>[];
      for (final span in overlaySpans(project)) {
        if (_cancelled) throw const ExportCancelled();
        final path = '${dir.path}/overlay_${overlays.length}.png';
        await _renderOverlay(span, width, height, path);
        overlays.add({'path': path, 'start': span.start, 'end': span.end});
      }
      if (_cancelled) throw const ExportCancelled();

      timer = Timer.periodic(const Duration(milliseconds: 250), (_) async {
        final value = await _channel.invokeMethod<double>('progress');
        if (value != null && (timer?.isActive ?? false)) onProgress(value.clamp(0, 1).toDouble());
      });

      final total = project.duration;
      await _channel.invokeMethod<void>('export', {
        'output': output,
        'width': width,
        'height': height,
        'clips': [
          for (final c in project.clips)
            if (c.duration > 0)
              {
                'path': MediaLibrary.pathFor(c.fileName),
                'image': c.isImage,
                // A photo only has a length.
                'start': c.isImage ? 0.0 : c.sourceStart,
                'end': c.isImage ? c.duration : c.sourceEnd,
                'speed': c.isImage ? 1.0 : c.speed,
                'volume': c.volume,
                if (c.look != Look.none) 'matrix': c.look.matrix,
              },
        ],
        'audio': [
          for (final a in project.audio)
            if (a.start < total - 0.05)
              {
                'path': MediaLibrary.pathFor(a.fileName),
                'start': a.start,
                'from': a.sourceStart,
                'volume': a.volume,
                'duration': a.duration < total - a.start ? a.duration : total - a.start,
              },
        ],
        'overlays': overlays,
        'fill': project.fill,
        'transitions': [
          for (final t in project.transitions)
            {'kind': t.kind.name, 'start': t.start, 'cut': t.cut, 'end': t.end},
        ],
      });
      saved = true;
      return output;
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') throw const ExportCancelled();
      if (e.code == 'photosDenied') throw const PhotosDenied();
      rethrow;
    } finally {
      timer?.cancel();
      if (!saved && await dir.exists()) await dir.delete(recursive: true);
    }
  }

  /// Keeps the screen on during other long work. An export does this by itself.
  static Future<void> keepAwake(bool on) => _channel.invokeMethod<void>('keepAwake', on);

  /// iPhone only: leaves a file that can be downloaded again out of the iCloud backup.
  static Future<void> keepOutOfBackup(String path) async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('keepOutOfBackup', path);
  }

  Future<void> cancel() async {
    _cancelled = true;
    await _channel.invokeMethod<void>('cancel');
  }

  static Future<void> _renderOverlay(OverlaySpan span, int width, int height, String path) async {
    final recorder = ui.PictureRecorder();
    TextOverlayPainter(texts: span.texts, captions: span.captions)
        .paint(ui.Canvas(recorder), ui.Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    await File(path).writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
  }
}
