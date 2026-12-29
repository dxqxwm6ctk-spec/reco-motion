import 'package:flutter/services.dart';

/// Plays a whole project natively and shows it in a texture. See PreviewPlayer on Android and iPhone.
class PreviewPlayer {
  PreviewPlayer({required void Function(String message) onError}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'error') onError('${call.arguments}');
    });
  }

  static const _channel = MethodChannel('recomotion/player');

  /// For a `Texture` widget. Null while closed.
  int? textureId;

  Future<void> open() async => textureId = await _channel.invokeMethod<int>('open');

  /// Shows [spec], made by `renderSpec`, paused at [at] seconds.
  Future<void> load(Map<String, Object> spec, double at) => _channel.invokeMethod<void>('load', {'spec': spec, 'at': at});

  Future<void> play({bool muted = false}) => _channel.invokeMethod<void>('play', {'muted': muted});
  Future<void> pause() => _channel.invokeMethod<void>('pause');
  Future<void> seek(double seconds) => _channel.invokeMethod<void>('seek', {'at': seconds});

  /// Seconds into the video, and if it has reached the end. Null while closed.
  Future<(double, bool)?> position() async {
    final p = await _channel.invokeMapMethod<String, Object?>('position');
    return p == null ? null : ((p['at']! as num).toDouble(), p['ended']! as bool);
  }

  /// Frees the video decoders and the memory.
  Future<void> close() async {
    textureId = null;
    await _channel.invokeMethod<void>('close');
  }

  /// Width / height of a video or photo file. Null if it cannot be read.
  static Future<double?> aspect(String path) async {
    final size = await _channel.invokeListMethod<int>('size', path);
    return size == null || size[1] <= 0 ? null : size[0] / size[1];
  }
}
