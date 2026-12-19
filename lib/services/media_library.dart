import 'dart:io';

import 'package:cross_file/cross_file.dart';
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
