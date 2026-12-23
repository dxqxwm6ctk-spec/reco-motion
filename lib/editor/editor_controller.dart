import 'dart:async';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

import '../models/project.dart';
import '../services/media_library.dart';

/// Holds the project being edited, plays it back and applies edits.
///
/// Playback: each source video file gets one [VideoPlayerController].
/// The clip under the playhead is "active"; when it reaches its end the next clip starts.
/// Music and voiceover items each get a just_audio [AudioPlayer] started at the right time.
class EditorController extends ChangeNotifier {
  EditorController(Project project) : _project = project.copy();

  Project _project;
  Project get project => _project;

  double _time = 0;
  double get currentTime => _time;
  double get duration => _project.duration;

  bool _playing = false;
  bool get isPlaying => _playing;

  String? selectedClipId;
  double pixelsPerSecond = 64;

  final Map<String, VideoPlayerController> _videos = {};
  final Map<String, AudioPlayer> _audioPlayers = {};
  int? _activeIndex;
  Timer? _ticker;
  DateTime? _tickStartWall;
  double _tickStartTime = 0;
  bool _disposed = false;

  final List<Project> _undo = [];
  final List<Project> _redo = [];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Controller of the clip under the playhead, shown in the preview.
  VideoPlayerController? get activeVideo {
    final i = _activeIndex;
    if (i == null || i >= _project.clips.length) return null;
    final c = _videos[_project.clips[i].fileName];
    return (c != null && c.value.isInitialized) ? c : null;
  }

  /// Shape (width / height) of the finished video: the shape of the first clip.
  double get frameAspect {
    final first = _project.clips.firstOrNull;
    final v = first == null ? null : _videos[first.fileName]?.value;
    return v != null && v.isInitialized ? v.aspectRatio : 9 / 16;
  }

  VideoClip? get selectedClip {
    for (final c in _project.clips) {
      if (c.id == selectedClipId) return c;
    }
    return null;
  }

  List<TextItem> get visibleTexts => _project.texts.where((t) => t.isVisibleAt(_time)).toList();
  List<TextItem> get visibleCaptions => _project.captions.where((t) => t.isVisibleAt(_time)).toList();

  // MARK: Setup

  Future<void> init() async {
    await _syncSources();
    await seek(0);
  }

  /// Creates players for new files and disposes players no longer used.
  Future<void> _syncSources() async {
    final videoFiles = _project.clips.map((c) => c.fileName).toSet();
    for (final name in videoFiles) {
      if (_videos.containsKey(name)) continue;
      final c = VideoPlayerController.file(File(MediaLibrary.pathFor(name)));
      _videos[name] = c;
      try {
        await c.initialize();
      } catch (e) {
        debugPrint('Video failed to load: $e');
      }
    }
    for (final name in _videos.keys.toList()) {
      if (!videoFiles.contains(name)) {
        await _videos.remove(name)?.dispose();
      }
    }

    final audioIds = _project.audio.map((a) => a.id).toSet();
    for (final item in _project.audio) {
      if (_audioPlayers.containsKey(item.id)) continue;
      final p = AudioPlayer();
      _audioPlayers[item.id] = p;
      try {
        await p.setFilePath(MediaLibrary.pathFor(item.fileName));
      } catch (e) {
        debugPrint('Audio failed to load: $e');
      }
    }
    for (final id in _audioPlayers.keys.toList()) {
      if (!audioIds.contains(id)) {
        await _audioPlayers.remove(id)?.dispose();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    for (final c in _videos.values) {
      c.dispose();
    }
    for (final p in _audioPlayers.values) {
      p.dispose();
    }
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // MARK: Playback

  Future<void> togglePlay() async {
    if (_playing) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (_project.clips.isEmpty) return;
    if (_time >= duration - 0.05) await seek(0);
    _playing = true;
    await _startClipAt(_time);
    _startAudioAt(_time);
    _tickStartWall = DateTime.now();
    _tickStartTime = _time;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
    _notify();
  }

  Future<void> pause() async {
    _playing = false;
    _ticker?.cancel();
    _ticker = null;
    await activeVideo?.pause();
    for (final p in _audioPlayers.values) {
      await p.pause();
    }
    _notify();
  }

  /// Moves the playhead. Used by scrubbing too.
  Future<void> seek(double seconds) async {
    _time = seconds.clamp(0, duration > 0 ? duration : 0).toDouble();
    final index = _project.clipIndexAt(_time);
    if (index != null) {
      final clip = _project.clips[index];
      final offset = _time - _project.clipStarts[index];
      if (_activeIndex != index) {
        await activeVideo?.pause();
        _activeIndex = index;
      }
      final c = _videos[clip.fileName];
      if (c != null && c.value.isInitialized) {
        await c.seekTo(_ms(clip.sourceStart + offset));
      }
    } else {
      _activeIndex = null;
    }
    _notify();
  }

  Future<void> _startClipAt(double time) async {
    final index = _project.clipIndexAt(time);
    if (index == null) return;
    _activeIndex = index;
    final clip = _project.clips[index];
    final c = _videos[clip.fileName];
    if (c == null || !c.value.isInitialized) return;
    await c.seekTo(_ms(clip.sourceStart + time - _project.clipStarts[index]));
    await c.play();
  }

  void _startAudioAt(double time) {
    for (final item in _project.audio) {
      final p = _audioPlayers[item.id];
      if (p == null) continue;
      final local = time - item.start;
      if (local >= 0 && local < item.duration) {
        p.seek(_ms(local));
        p.play();
      }
    }
  }

  Future<void> _tick() async {
    if (!_playing || _tickStartWall == null) return;
    final elapsed = DateTime.now().difference(_tickStartWall!).inMilliseconds / 1000.0;
    final previous = _time;
    _time = (_tickStartTime + elapsed).clamp(0, duration).toDouble();

    // Start audio items whose start time was just passed.
    for (final item in _project.audio) {
      if (previous < item.start && _time >= item.start) {
        final p = _audioPlayers[item.id];
        p?.seek(Duration.zero);
        p?.play();
      }
      if (previous < item.start + item.duration && _time >= item.start + item.duration) {
        _audioPlayers[item.id]?.pause();
      }
    }

    // Move to the next clip when the current one ends.
    final index = _project.clipIndexAt(_time);
    if (_time >= duration - 0.01) {
      await pause();
      return;
    }
    if (index != null && index != _activeIndex) {
      await activeVideo?.pause();
      await _startClipAt(_time);
      // Re-anchor the clock to the new clip so drift does not build up.
      _tickStartWall = DateTime.now();
      _tickStartTime = _time;
    }
    _notify();
  }

  Duration _ms(double seconds) => Duration(milliseconds: (seconds * 1000).round());

  // MARK: Editing

  Future<void> _edit(void Function(Project p) change, {bool reloadSources = true}) async {
    await pause();
    _undo.add(_project.copy());
    if (_undo.length > 50) _undo.removeAt(0);
    _redo.clear();
    change(_project);
    if (reloadSources) await _syncSources();
    await seek(_time);
  }

  Future<void> undo() async {
    if (_undo.isEmpty) return;
    await pause();
    _redo.add(_project.copy());
    _project = _undo.removeLast();
    selectedClipId = null;
    await _syncSources();
    await seek(_time);
  }

  Future<void> redo() async {
    if (_redo.isEmpty) return;
    await pause();
    _undo.add(_project.copy());
    _project = _redo.removeLast();
    selectedClipId = null;
    await _syncSources();
    await seek(_time);
  }

  void select(VideoClip clip) {
    selectedClipId = selectedClipId == clip.id ? null : clip.id;
    _notify();
  }

  void clearSelection() {
    selectedClipId = null;
    _notify();
  }

  void selectClipUnderPlayhead() {
    final i = _project.clipIndexAt(_time);
    if (i == null) return;
    selectedClipId = _project.clips[i].id;
    _notify();
  }

  void setZoom(double pps) {
    pixelsPerSecond = pps.clamp(16, 320).toDouble();
    _notify();
  }

  /// Splits the clip under the playhead. Returns false if the playhead is too close to an edge.
  Future<bool> splitAtPlayhead() async {
    final i = _project.clipIndexAt(_time);
    if (i == null) return false;
    final clip = _project.clips[i];
    final offset = _time - _project.clipStarts[i];
    if (offset <= 0.1 || offset >= clip.duration - 0.1) return false;
    await _edit((p) {
      final first = VideoClip(
        id: clip.id,
        fileName: clip.fileName,
        sourceStart: clip.sourceStart,
        sourceEnd: clip.sourceStart + offset,
      );
      final second = VideoClip(
        fileName: clip.fileName,
        sourceStart: clip.sourceStart + offset,
        sourceEnd: clip.sourceEnd,
      );
      p.clips[i] = first;
      p.clips.insert(i + 1, second);
    }, reloadSources: false);
    selectedClipId = null;
    _notify();
    return true;
  }

  Future<void> deleteSelectedClip() async {
    final id = selectedClipId;
    if (id == null) return;
    selectedClipId = null;
    await _edit((p) => p.clips.removeWhere((c) => c.id == id));
  }

  /// Adds imported videos to the end of the main track.
  Future<void> appendVideos(List<XFile> files) async {
    final clips = <VideoClip>[];
    for (final f in files) {
      final name = await MediaLibrary.importFile(f);
      final seconds = await MediaLibrary.videoDuration(name);
      if (seconds > 0) clips.add(VideoClip(fileName: name, sourceStart: 0, sourceEnd: seconds));
    }
    if (clips.isEmpty) return;
    await _edit((p) => p.clips.addAll(clips));
  }

  // MARK: Text

  Future<TextItem> addText(String defaultText) async {
    final remaining = duration - _time;
    final item = TextItem(
      text: defaultText,
      start: _time,
      duration: remaining < 0.5 ? 0.5 : (remaining > 3 ? 3 : remaining),
    );
    await _edit((p) => p.texts.add(item), reloadSources: false);
    return item;
  }

  Future<void> updateText(TextItem updated) async {
    await _edit((p) {
      final i = p.texts.indexWhere((t) => t.id == updated.id);
      if (i >= 0) {
        p.texts[i] = TextItem(id: updated.id, text: updated.text, start: updated.start, duration: updated.duration);
      }
    }, reloadSources: false);
  }

  Future<void> deleteText(String id) async {
    await _edit((p) => p.texts.removeWhere((t) => t.id == id), reloadSources: false);
  }

  // MARK: Audio

  Future<void> addAudio(XFile file, AudioKind kind) async {
    final name = await MediaLibrary.importFile(file, fallbackExtension: 'm4a');
    final probe = AudioPlayer();
    double seconds = 0;
    try {
      final d = await probe.setFilePath(MediaLibrary.pathFor(name));
      seconds = (d?.inMilliseconds ?? 0) / 1000.0;
    } catch (_) {
      seconds = 0;
    } finally {
      await probe.dispose();
    }
    if (seconds <= 0) return;
    final dot = file.name.lastIndexOf('.');
    final title = dot > 0 ? file.name.substring(0, dot) : file.name;
    final item = AudioItem(kind: kind, fileName: name, name: title, start: _time, duration: seconds);
    await _edit((p) => p.audio.add(item));
  }

  Future<void> deleteAudio(String id) async {
    await _edit((p) => p.audio.removeWhere((a) => a.id == id));
  }
}
