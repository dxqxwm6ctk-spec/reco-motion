import 'dart:async';
import 'dart:io';

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';

import 'media_library.dart';

/// Makes small frames from video files for the timeline and project cards,
/// and keeps them in the cache folder.
class Thumbnails {
  Thumbnails._();

  static final _plugin = FcNativeVideoThumbnail();
  static final Map<String, Future<File?>> _pending = {};

  /// Frame of [fileName] near [seconds]. Rounded to a quarter second so nearby frames are reused.
  static Future<File?> frame(String fileName, double seconds, {int size = 160}) {
    // Photos are always PNG files.
    if (fileName.endsWith('.png')) return _pending.putIfAbsent(fileName, () async => File(MediaLibrary.pathFor(fileName)));
    final ms = ((seconds * 4).round() * 250).clamp(0, 1 << 31).toInt();
    final key = '${fileName}_${ms}_$size';
    return _pending.putIfAbsent(key, () => _make(fileName, ms, size, key));
  }

  // Newest first, because that is what is on the screen now, and two at a time, because each
  // one needs a video decoder that the preview also wants.
  static final List<void Function()> _queue = [];
  static int _busy = 0;

  static Future<void> _turn() async {
    if (_busy >= 2) {
      final turn = Completer<void>();
      _queue.add(turn.complete);
      await turn.future;
    }
    _busy++;
  }

  static void _done() {
    _busy--;
    if (_queue.isNotEmpty) _queue.removeLast()();
  }

  static Future<File?> _make(String fileName, int ms, int size, String key) async {
    final dest = File('${MediaLibrary.thumbDir.path}/$key.jpg');
    // An empty file is left behind if the app was killed while writing it.
    if (await dest.exists() && await dest.length() > 0) return dest;
    await _turn();
    try {
      final ok = await _plugin.saveThumbnailToFile(
        srcFile: MediaLibrary.pathFor(fileName),
        destFile: dest.path,
        width: size,
        height: size,
        quality: 70,
        at: FcVideoThumbnailTime(ms, FcVideoThumbnailTimeUnit.milliseconds),
      );
      return ok ? dest : null;
    } catch (_) {
      _pending.remove(key);
      return null;
    } finally {
      _done();
    }
  }
}
