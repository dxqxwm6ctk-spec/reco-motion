import 'package:uuid/uuid.dart';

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
    List<AudioItem>? audio,
    List<TextItem>? texts,
    List<TextItem>? captions,
  })  : id = id ?? newId(),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        clips = clips ?? [],
        audio = audio ?? [],
        texts = texts ?? [],
        captions = captions ?? [];

  final String id;
  String name;
  final DateTime createdAt;
  DateTime updatedAt;

  /// Main video track, played one after another.
  final List<VideoClip> clips;

  /// Voiceover and music items, placed freely on their own tracks.
  final List<AudioItem> audio;

  /// Text overlays.
  final List<TextItem> texts;

  /// Captions (auto captions will fill this later).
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
        'audio': audio.map((e) => e.toJson()).toList(),
        'texts': texts.map((e) => e.toJson()).toList(),
        'captions': captions.map((e) => e.toJson()).toList(),
      };

  factory Project.fromJson(Map<String, dynamic> json) => Project(
        id: json['id'] as String,
        name: json['name'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        clips: _list(json['clips'], VideoClip.fromJson),
        audio: _list(json['audio'], AudioItem.fromJson),
        texts: _list(json['texts'], TextItem.fromJson),
        captions: _list(json['captions'], TextItem.fromJson),
      );

  /// Deep copy, used for undo and redo.
  Project copy() => Project.fromJson(toJson());
}

List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) parse) {
  if (raw is! List) return [];
  return raw.whereType<Map<String, dynamic>>().map(parse).toList();
}

class VideoClip {
  VideoClip({
    String? id,
    required this.fileName,
    required this.sourceStart,
    required this.sourceEnd,
  }) : id = id ?? newId();

  final String id;

  /// File name inside the app's Media folder.
  final String fileName;

  /// Part of the source file that is used, in seconds.
  double sourceStart;
  double sourceEnd;

  double get duration => (sourceEnd - sourceStart).clamp(0, double.infinity).toDouble();

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'sourceStart': sourceStart,
        'sourceEnd': sourceEnd,
      };

  factory VideoClip.fromJson(Map<String, dynamic> json) => VideoClip(
        id: json['id'] as String,
        fileName: json['fileName'] as String,
        sourceStart: (json['sourceStart'] as num).toDouble(),
        sourceEnd: (json['sourceEnd'] as num).toDouble(),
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
  }) : id = id ?? newId();

  final String id;
  final AudioKind kind;
  final String fileName;
  final String name;

  /// Position on the timeline, in seconds.
  double start;
  double duration;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'fileName': fileName,
        'name': name,
        'start': start,
        'duration': duration,
      };

  factory AudioItem.fromJson(Map<String, dynamic> json) => AudioItem(
        id: json['id'] as String,
        kind: AudioKind.values.byName(json['kind'] as String),
        fileName: json['fileName'] as String,
        name: json['name'] as String,
        start: (json['start'] as num).toDouble(),
        duration: (json['duration'] as num).toDouble(),
      );
}

class TextItem {
  TextItem({
    String? id,
    required this.text,
    required this.start,
    required this.duration,
  }) : id = id ?? newId();

  final String id;
  String text;
  double start;
  double duration;

  bool isVisibleAt(double time) => time >= start && time < start + duration;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'start': start,
        'duration': duration,
      };

  factory TextItem.fromJson(Map<String, dynamic> json) => TextItem(
        id: json['id'] as String,
        text: json['text'] as String,
        start: (json['start'] as num).toDouble(),
        duration: (json['duration'] as num).toDouble(),
      );
}
