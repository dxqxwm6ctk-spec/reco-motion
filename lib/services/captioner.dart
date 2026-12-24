import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

import '../models/project.dart';
import 'exporter.dart';
import 'media_library.dart';

/// Something said, in seconds of the timeline.
typedef Phrase = ({String text, double start, double end});

/// A stretch of a media file that is heard on the timeline.
class _Heard {
  const _Heard(this.path, this.from, this.length, this.start, this.speed);

  final String path;
  final double from;
  final double length;
  final double start;
  final double speed;
}

class CaptionsCancelled implements Exception {
  const CaptionsCancelled();
}

/// Writes captions from what is said in a project. The speech is recognised on the phone;
/// only the speech model is downloaded, once.
class Captioner {
  final _whisper = WhisperController();
  bool _cancelled = false;

  /// The work stops at the next step.
  void cancel() => _cancelled = true;

  void _check() {
    if (_cancelled) throw const CaptionsCancelled();
  }

  Future<bool> hasModel(WhisperModel model) async {
    final file = File(await _whisper.getPath(model));
    return await file.exists() && await file.length() == model.sizeBytes;
  }

  /// [onProgress] gets values from 0 to 1.
  Future<void> download(WhisperModel model, void Function(double) onProgress) async {
    final partial = File('${await _whisper.getPath(model)}.download');
    final timer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (partial.existsSync()) onProgress((partial.lengthSync() / model.sizeBytes).clamp(0, 1).toDouble());
    });
    try {
      await Exporter.keepOutOfBackup(await _whisper.downloadModel(model));
    } finally {
      timer.cancel();
    }
    _check();
  }

  /// [language] is a code such as `ar`, or `auto`.
  Future<List<TextItem>> run(
    Project project,
    WhisperModel model,
    String language,
    void Function(double) onProgress,
  ) async {
    final starts = project.clipStarts;
    final voices = [
      for (final a in project.audio)
        if (a.kind == AudioKind.voiceover && a.volume > 0)
          _Heard(MediaLibrary.pathFor(a.fileName), a.sourceStart, a.duration, a.start, 1),
    ];
    final clips = [
      for (final (i, c) in project.clips.indexed)
        if (!c.isImage && c.volume > 0)
          _Heard(MediaLibrary.pathFor(c.fileName), c.sourceStart, c.sourceEnd - c.sourceStart, starts[i], c.speed),
    ];
    final all = [...voices, ...clips];
    final total = all.fold(0.0, (sum, h) => sum + h.length);
    var done = 0.0;
    Future<List<Phrase>> listen(List<_Heard> list) async {
      final result = <Phrase>[];
      for (final heard in list) {
        _check();
        result.addAll(await _transcribe(heard, model, language, (part) => onProgress((done + heard.length * part) / total)));
        done += heard.length;
      }
      return result;
    }

    try {
      final spoken = await listen(voices);
      final inClips = await listen(clips);
      _check();
      return toCaptions(voice: spoken, clips: inClips, duration: project.duration);
    } finally {
      await _whisper.releaseModel();
    }
  }

  Future<List<Phrase>> _transcribe(
      _Heard heard, WhisperModel model, String language, void Function(double) onProgress) async {
    final temp = await getTemporaryDirectory();
    final wav = File('${temp.path}/speech_${newId()}.wav');
    try {
      final session = await FFmpegKit.executeWithArguments([
        '-y', '-ss', '${heard.from}', '-t', '${heard.length}', '-i', heard.path, //
        '-vn', '-ac', '1', '-ar', '16000', '-c:a', 'pcm_s16le', wav.path,
      ]);
      // A clip without sound also ends here.
      if (!ReturnCode.isSuccess(await session.getReturnCode()) || !await wav.exists()) return const [];
      final levels = loudness(await wav.readAsBytes());
      if (!levels.any((v) => v > _quiet)) return const [];

      final result = await _whisper.transcribe(
        model: model,
        audioPath: wav.path,
        lang: language,
        withSegments: true,
        suppressNonSpeechTokens: true,
        maxContext: 0,
        keepModelLoaded: true,
        onProgress: (p) => onProgress(p / 100),
      );
      if (result == null) throw StateError('Speech recognition failed');
      double at(Duration d) => d.inMilliseconds / 1000;
      return [
        for (final s in result.transcription.segments ?? const <WhisperTranscribeSegment>[])
          if (isSpeech(s.text, levels, at(s.fromTs), at(s.toTs)))
            (
              text: s.text.trim(),
              start: heard.start + at(s.fromTs) / heard.speed,
              end: heard.start + math.min(at(s.toTs), heard.length) / heard.speed,
            ),
      ];
    } finally {
      if (await wav.exists()) await wav.delete();
    }
  }

  static const _quiet = 0.006;

  /// Loudness (RMS, 0 to 1) of every tenth of a second of a 16 kHz mono WAV file.
  @visibleForTesting
  static List<double> loudness(Uint8List wav) {
    // The sound starts after the "data" mark and its length.
    var at = 12;
    final view = ByteData.sublistView(wav);
    while (at + 8 <= wav.length && String.fromCharCodes(wav, at, at + 4) != 'data') {
      at += 8 + view.getUint32(at + 4, Endian.little);
    }
    at += 8;
    const window = 1600;
    final levels = <double>[];
    for (; at + 2 <= wav.length; at += window * 2) {
      final end = math.min(at + window * 2, wav.length - 1);
      var sum = 0.0;
      var count = 0;
      for (var i = at; i < end; i += 2, count++) {
        final v = view.getInt16(i, Endian.little) / 32768;
        sum += v * v;
      }
      if (count > 0) levels.add(math.sqrt(sum / count));
    }
    return levels;
  }

  // The model learned from subtitles, and writes their credits when nobody is speaking.
  static final _invented = RegExp(r'نانسي قنقر|اشتركوا في القناة|Subtitles by|Amara\.org', caseSensitive: false);

  @visibleForTesting
  static bool isSpeech(String text, List<double> levels, double from, double to) {
    final words = text.replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)|[♪♫*]'), '').trim();
    if (words.isEmpty || _invented.hasMatch(words)) return false;
    final first = (from * 10).floor().clamp(0, levels.length).toInt();
    final last = (to * 10).ceil().clamp(first, levels.length).toInt();
    return levels.sublist(first, last).any((v) => v > _quiet);
  }

  /// Short captions in order, one at a time. The voiceover wins over what the clips say.
  @visibleForTesting
  static List<TextItem> toCaptions({
    required List<Phrase> voice,
    required List<Phrase> clips,
    required double duration,
  }) {
    final phrases = [
      ...voice,
      for (final c in clips)
        if (!voice.any((v) => c.start < v.end && v.start < c.end)) c,
    ]..sort((a, b) => a.start.compareTo(b.start));

    final items = <TextItem>[];
    for (final (i, p) in phrases.indexed) {
      var end = math.min(p.end, duration);
      if (i + 1 < phrases.length) end = math.min(end, phrases[i + 1].start);
      if (end - p.start < 0.1) continue;
      final parts = _split(p.text);
      final letters = parts.fold(0, (sum, t) => sum + t.length);
      var at = p.start;
      for (final part in parts) {
        final length = (end - p.start) * part.length / letters;
        items.add(TextItem(text: part, start: at, duration: length, boxed: true));
        at += length;
      }
    }
    return items;
  }

  static List<String> _split(String text) {
    const longest = 42;
    final count = (text.length / longest).ceil();
    if (count < 2) return [text];
    final target = text.length / count;
    final parts = <String>[];
    var line = '';
    for (final word in text.split(RegExp(r'\s+'))) {
      if (line.isNotEmpty && line.length + word.length / 2 > target && parts.length < count - 1) {
        parts.add(line);
        line = word;
      } else {
        line = line.isEmpty ? word : '$line $word';
      }
    }
    if (line.isNotEmpty) parts.add(line);
    return parts;
  }
}
