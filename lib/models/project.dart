import 'package:uuid/uuid.dart';

import 'looks.dart';

const _uuid = Uuid();

String newId() => _uuid.v4();

/// A video project. Saved as JSON on the device.
class Project {
  Project({
    String? id,
    required this.name,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<VideoClip>? clips,
    List<LayerItem>? layers,
    List<AudioItem>? audio,
    List<TextItem>? texts,
    List<TextItem>? captions,
    this.shape = FrameShape.original,
    this.fill = false,
  })  : id = id ?? newId(),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        clips = clips ?? [],
        layers = layers ?? [],
        audio = audio ?? [],
        texts = texts ?? [],
        captions = captions ?? [];

  final String id;
  String name;
  final DateTime createdAt;
  DateTime updatedAt;

  /// Shape of the finished video.
  FrameShape shape;

  /// Clips fill the frame and lose their edges, instead of getting black bars.
  bool fill;

  /// Main video track, played one after another.
  final List<VideoClip> clips;

  /// Videos and photos over the main track, from the lowest to the highest.
  final List<LayerItem> layers;

  /// Voiceover and music items, placed freely on their own tracks.
  final List<AudioItem> audio;

  /// Text overlays.
  final List<TextItem> texts;

  /// Captions, shown at the bottom of the frame.
  final List<TextItem> captions;

  /// Total length of the main video track in seconds.
  double get duration => clips.fold(0, (sum, c) => sum + c.duration);

  /// Start time of each clip on the timeline, same order as [clips].
  List<double> get clipStarts {
    final result = <double>[];
    var cursor = 0.0;
    for (final clip in clips) {
      result.add(cursor);
      cursor += clip.duration;
    }
    return result;
  }

  /// Index of the clip playing at [time], or null if there is none.
  int? clipIndexAt(double time) {
    if (clips.isEmpty) return null;
    final starts = clipStarts;
    for (var i = 0; i < clips.length; i++) {
      if (time >= starts[i] && time < starts[i] + clips[i].duration) return i;
    }
    return time >= duration ? clips.length - 1 : null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'clips': clips.map((e) => e.toJson()).toList(),
        'layers': layers.map((e) => e.toJson()).toList(),
        'audio': audio.map((e) => e.toJson()).toList(),
        'texts': texts.map((e) => e.toJson()).toList(),
        'captions': captions.map((e) => e.toJson()).toList(),
        'shape': shape.name,
        'fill': fill,
      };

  factory Project.fromJson(Map<String, dynamic> json) => Project(
        id: json['id'] as String,
        name: json['name'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        clips: _list(json['clips'], VideoClip.fromJson),
        layers: _list(json['layers'], LayerItem.fromJson),
        audio: _list(json['audio'], AudioItem.fromJson),
        texts: _list(json['texts'], TextItem.fromJson),
        captions: _list(json['captions'], TextItem.fromJson),
        shape: _named(FrameShape.values, json['shape'], FrameShape.original),
        fill: json['fill'] as bool? ?? false,
      );

  /// A new project with the same content. It must get its own media files.
  Project duplicate(String name) => Project.fromJson({
        ...toJson(),
        'id': newId(),
        'name': name,
        'createdAt': DateTime.now().toIso8601String(),
      });

  /// The transition at every cut that has one. The cut is in the middle of it.
  List<TransitionSpan> get transitions {
    final starts = clipStarts;
    return [
      for (var i = 1; i < clips.length; i++)
        if (clips[i].transition != ClipTransition.none)
          TransitionSpan(
            kind: clips[i].transition,
            start: starts[i] - _half(clips[i - 1]),
            cut: starts[i],
            end: starts[i] + _half(clips[i]),
          ),
    ];
  }

  // Short clips get a shorter transition, so two of them never overlap.
  static double _half(VideoClip c) => c.duration < 0.8 ? c.duration / 2 : 0.4;

  /// Deep copy, used for undo and redo.
  Project copy() => Project.fromJson(toJson());
}

List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) parse) {
  if (raw is! List) return [];
  return raw.whereType<Map<String, dynamic>>().map(parse).toList();
}

T _named<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

class VideoClip {
  VideoClip({
    String? id,
    required this.fileName,
    required this.sourceStart,
    required this.sourceEnd,
    double? sourceLength,
    this.isImage = false,
    this.speed = 1,
    this.volume = 1,
    this.look = Look.none,
    this.transition = ClipTransition.none,
  })  : id = id ?? newId(),
        sourceLength = sourceLength ?? sourceEnd;

  /// The longest time a photo can stay on screen.
  static const maxImageSeconds = 60.0;
  static const minSeconds = 0.2;

  final String id;

  /// File name inside the app's Media folder.
  final String fileName;

  /// Part of the source file that is used, in seconds.
  double sourceStart;
  double sourceEnd;

  /// Length of the whole source file, the limit when the clip is made longer again.
  double sourceLength;

  /// A photo. It is always saved as an upright PNG.
  final bool isImage;

  double speed;
  double volume;
  Look look;

  /// How the clip before this one changes into it.
  ClipTransition transition;

  /// Time on the timeline.
  double get duration => ((sourceEnd - sourceStart) / speed).clamp(0, double.infinity).toDouble();

  /// The moment of the source file that is shown [offset] seconds into the clip.
  double sourceAt(double offset) => sourceStart + offset * speed;

  /// Cuts the start or end to [source] seconds, inside what the file has.
  void trimStart(double source) =>
      sourceStart = source.clamp(0, _atLeast(0, sourceEnd - minSeconds * speed)).toDouble();
  void trimEnd(double source) {
    final min = sourceStart + minSeconds * speed;
    sourceEnd = source.clamp(min, _atLeast(min, isImage ? maxImageSeconds : sourceLength)).toDouble();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'sourceStart': sourceStart,
        'sourceEnd': sourceEnd,
        'sourceLength': sourceLength,
        'isImage': isImage,
        'speed': speed,
        'volume': volume,
        'look': look.name,
        'transition': transition.name,
      };

  factory VideoClip.fromJson(Map<String, dynamic> json) => VideoClip(
        id: json['id'] as String,
        fileName: json['fileName'] as String,
        sourceStart: (json['sourceStart'] as num).toDouble(),
        sourceEnd: (json['sourceEnd'] as num).toDouble(),
        sourceLength: (json['sourceLength'] as num?)?.toDouble(),
        isImage: json['isImage'] as bool? ?? false,
        speed: (json['speed'] as num?)?.toDouble() ?? 1,
        volume: (json['volume'] as num?)?.toDouble() ?? 1,
        look: _named(Look.values, json['look'], Look.none),
        transition: _named(ClipTransition.values, json['transition'], ClipTransition.none),
      );
}

double _atLeast(double min, double value) => value < min ? min : value;

/// A video or photo that floats over the main track.
class LayerItem {
  LayerItem({
    required this.clip,
    required this.start,
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 0.5,
    this.rotation = 0,
    this.opacity = 1,
  });

  /// What it shows: the file, the part of it, its speed, sound and filter.
  final VideoClip clip;

  String get id => clip.id;

  /// Position on the timeline, in seconds.
  double start;
  double get end => start + clip.duration;

  /// Centre in the frame, from 0 to 1.
  double x;
  double y;

  /// 1 fits the whole frame.
  double scale;

  /// Degrees, clockwise.
  double rotation;

  /// From 0 to 1.
  double opacity;

  Map<String, dynamic> toJson() => {
        'clip': clip.toJson(),
        'start': start,
        'x': x,
        'y': y,
        'scale': scale,
        'rotation': rotation,
        'opacity': opacity,
      };

  factory LayerItem.fromJson(Map<String, dynamic> json) => LayerItem(
        clip: VideoClip.fromJson(json['clip'] as Map<String, dynamic>),
        start: (json['start'] as num).toDouble(),
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        scale: (json['scale'] as num).toDouble(),
        rotation: (json['rotation'] as num).toDouble(),
        opacity: (json['opacity'] as num).toDouble(),
      );
}

enum AudioKind { voiceover, music }

class AudioItem {
  AudioItem({
    String? id,
    required this.kind,
    required this.fileName,
    required this.name,
    required this.start,
    required this.duration,
    this.sourceStart = 0,
    double? sourceLength,
    this.volume = 1,
  })  : id = id ?? newId(),
        sourceLength = sourceLength ?? sourceStart + duration;

  final String id;
  final AudioKind kind;
  final String fileName;
  final String name;

  /// Position on the timeline, in seconds.
  double start;
  double duration;

  /// Where in the file the sound begins, and how long the file is.
  double sourceStart;
  double sourceLength;
  double volume;

  static const minSeconds = 0.3;

  /// Moves the start by [delta] seconds; the end stays where it is.
  void trimStart(double delta) {
    final low = -sourceStart > -start ? -sourceStart : -start;
    final high = _atLeast(low, duration - minSeconds);
    final d = delta.clamp(low, high).toDouble();
    start += d;
    sourceStart += d;
    duration -= d;
  }

  void trimEnd(double delta) =>
      duration = (duration + delta).clamp(minSeconds, _atLeast(minSeconds, sourceLength - sourceStart)).toDouble();

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'fileName': fileName,
        'name': name,
        'start': start,
        'duration': duration,
        'sourceStart': sourceStart,
        'sourceLength': sourceLength,
        'volume': volume,
      };

  factory AudioItem.fromJson(Map<String, dynamic> json) => AudioItem(
        id: json['id'] as String,
        kind: AudioKind.values.byName(json['kind'] as String),
        fileName: json['fileName'] as String,
        name: json['name'] as String,
        start: (json['start'] as num).toDouble(),
        duration: (json['duration'] as num).toDouble(),
        sourceStart: (json['sourceStart'] as num?)?.toDouble() ?? 0,
        sourceLength: (json['sourceLength'] as num?)?.toDouble(),
        volume: (json['volume'] as num?)?.toDouble() ?? 1,
      );
}

class TextItem {
  TextItem({
    String? id,
    required this.text,
    required this.start,
    required this.duration,
    this.color = 0xFFFFFFFF,
    this.size = 1,
    this.boxed = false,
    this.x,
    this.y,
  }) : id = id ?? newId();

  static const minSize = 0.5;
  static const maxSize = 3.0;

  final String id;
  String text;
  double start;
  double duration;

  /// ARGB colour.
  int color;

  /// 1 is the normal size.
  double size;

  /// Dark box behind the text, for busy videos.
  bool boxed;

  /// Centre of the text in the frame, from 0 to 1. Null until the user moves it.
  double? x;
  double? y;

  static const minSeconds = 0.3;

  bool isVisibleAt(double time) => time >= start && time < start + duration;

  void trimStart(double delta) {
    final d = delta.clamp(-start, _atLeast(-start, duration - minSeconds)).toDouble();
    start += d;
    duration -= d;
  }

  void trimEnd(double delta) => duration = _atLeast(minSeconds, duration + delta);

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'start': start,
        'duration': duration,
        'color': color,
        'size': size,
        'boxed': boxed,
        'x': x,
        'y': y,
      };

  factory TextItem.fromJson(Map<String, dynamic> json) => TextItem(
        id: json['id'] as String,
        text: json['text'] as String,
        start: (json['start'] as num).toDouble(),
        duration: (json['duration'] as num).toDouble(),
        color: json['color'] as int? ?? 0xFFFFFFFF,
        size: (json['size'] as num?)?.toDouble() ?? 1,
        boxed: json['boxed'] as bool? ?? false,
        x: (json['x'] as num?)?.toDouble(),
        y: (json['y'] as num?)?.toDouble(),
      );
}
