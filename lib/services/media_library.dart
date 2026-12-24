import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../models/project.dart';

/// Imported files are copied into the `Media` folder in app documents.
/// Projects only keep the file name, because the app folder path can change.
class MediaLibrary {
  MediaLibrary._();

  static late Directory _mediaDir;
  static late Directory _thumbDir;

  static Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    _mediaDir = Directory('${docs.path}/Media');
    await _mediaDir.create(recursive: true);
    final cache = await getTemporaryDirectory();
    _thumbDir = Directory('${cache.path}/thumbs');
    await _thumbDir.create(recursive: true);
  }

  static Directory get thumbDir => _thumbDir;

  static String pathFor(String fileName) => '${_mediaDir.path}/$fileName';

  /// Copies [file] into the media folder and returns its new file name.
  static Future<String> importFile(XFile file, {String fallbackExtension = 'mp4'}) async {
    final dot = file.name.lastIndexOf('.');
    final ext = dot >= 0 && dot < file.name.length - 1 ? file.name.substring(dot + 1) : fallbackExtension;
    final name = '${newId()}.$ext';
    await file.saveTo(pathFor(name));
    return name;
  }

  static const _imageExtensions = {'jpg', 'jpeg', 'png', 'heic', 'heif', 'webp', 'gif', 'bmp'};

  /// Imports videos and photos as clips. Files that cannot be read are left out.
  static Future<List<VideoClip>> importClips(List<XFile> files) async {
    final clips = <VideoClip>[];
    for (final f in files) {
      if (_imageExtensions.contains(f.name.split('.').last.toLowerCase())) {
        final name = await _importImage(f);
        if (name != null) clips.add(VideoClip(fileName: name, sourceStart: 0, sourceEnd: 3, isImage: true));
        continue;
      }
      final name = await importFile(f);
      final seconds = await videoDuration(name);
      if (seconds > 0) {
        clips.add(VideoClip(fileName: name, sourceStart: 0, sourceEnd: seconds));
      } else {
        await delete(name);
      }
    }
    return clips;
  }

  /// Saves a photo as an upright PNG of a sensible size, so HEIC files and camera
  /// rotation need no care anywhere else.
  static Future<String?> _importImage(XFile file) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
      final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
        final scale = 2560 / math.max(w, h);
        return scale >= 1
            ? const ui.TargetImageSize()
            : ui.TargetImageSize(width: (w * scale).round(), height: (h * scale).round());
      });
      final image = (await codec.getNextFrame()).image;
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      final name = '${newId()}.png';
      await File(pathFor(name)).writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
      return name;
    } catch (e) {
      debugPrint('Photo failed to load: $e');
      return null;
    }
  }

  /// Width / height of a photo saved by [importClips].
  static Future<double> imageAspect(String fileName) async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(pathFor(fileName));
    final info = await ui.ImageDescriptor.encoded(buffer);
    final aspect = info.width / info.height;
    info.dispose();
    buffer.dispose();
    return aspect;
  }

  /// Copies a file inside the media folder and returns the new name.
  static Future<String> copy(String fileName) async {
    final name = '${newId()}.${fileName.split('.').last}';
    await File(pathFor(fileName)).copy(pathFor(name));
    return name;
  }

  static Future<void> delete(String fileName) async {
    final f = File(pathFor(fileName));
    if (await f.exists()) await f.delete();
  }

  /// Reads a video's length in seconds. Returns 0 if it cannot be read.
  static Future<double> videoDuration(String fileName) async {
    final controller = VideoPlayerController.file(File(pathFor(fileName)));
    try {
      await controller.initialize();
      return controller.value.duration.inMilliseconds / 1000.0;
    } catch (_) {
      return 0;
    } finally {
      await controller.dispose();
    }
  }
}
