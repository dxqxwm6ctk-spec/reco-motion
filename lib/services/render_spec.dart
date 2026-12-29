import '../models/looks.dart';
import '../models/project.dart';
import 'media_library.dart';

/// Describes the finished video for the native side: VideoComposer on Android and iPhone.
/// The preview and the export send the same thing, so what is seen is what is saved.
/// Texts are not in it: Flutter draws them over the preview and gives the export pictures of them.
Map<String, Object> renderSpec(Project project, {required int width, required int height}) {
  final total = project.duration;
  return {
    'width': width,
    'height': height,
    'fill': project.fill,
    'clips': [
      for (final c in project.clips)
        if (c.duration > 0) _clip(c),
    ],
    // From the lowest to the highest. The part after the end of the main track is left out.
    'layers': [
      for (final l in project.layers)
        if (l.clip.duration > 0 && l.start < total - 0.05)
          {
            ..._clip(l.clip),
            if (l.end > total) 'end': _source(l.clip) + (total - l.start) * _speed(l.clip),
            'at': l.start,
            'x': l.x,
            'y': l.y,
            'scale': l.scale,
            'rotation': l.rotation,
            'opacity': l.opacity,
          },
    ],
    'audio': [
      for (final a in project.audio)
        if (a.start < total - 0.05)
          {
            'path': MediaLibrary.pathFor(a.fileName),
            'start': a.start,
            'from': a.sourceStart,
            'length': a.sourceLength,
            'volume': a.volume,
            'duration': a.duration < total - a.start ? a.duration : total - a.start,
          },
    ],
    'transitions': [
      for (final t in project.transitions) {'kind': t.kind.name, 'start': t.start, 'cut': t.cut, 'end': t.end},
    ],
  };
}

// A photo only has a length.
double _source(VideoClip c) => c.isImage ? 0 : c.sourceStart;
double _speed(VideoClip c) => c.isImage ? 1 : c.speed;

Map<String, Object> _clip(VideoClip c) => {
      'path': MediaLibrary.pathFor(c.fileName),
      'image': c.isImage,
      'start': _source(c),
      'end': c.isImage ? c.duration : c.sourceEnd,
      'length': c.isImage ? c.duration : c.sourceLength,
      'speed': _speed(c),
      'volume': c.volume,
      if (c.look != Look.none) 'matrix': c.look.matrix,
    };
