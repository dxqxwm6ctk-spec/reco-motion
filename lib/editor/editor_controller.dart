import 'dart:async';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

import '../models/looks.dart';
import '../models/project.dart';
import '../services/media_library.dart';

/// Holds the project being edited, plays it back and applies edits.
///
/// Playback: each source video file gets one [VideoPlayerController].
/// The clip under the playhead is "active"; when it reaches its end the next clip starts.
/// Music and voiceover items each get a just_audio [AudioPlayer] started at the right time.
class EditorController extends ChangeNotifier {
  EditorController(Project project, {this.onChanged}) : _project = project.copy();

  /// Called after every edit, to save it.
  final void Function(Project project)? onChanged;

  Project _project;
  Project get project => _project;

  double _time = 0;
  double get currentTime => _time;
  double get duration => _project.duration;

  bool _playing = false;
  bool get isPlaying => _playing;

  /// The selected clip, sound or text.
  String? selectedId;
  double pixelsPerSecond = 64;

  final Map<String, VideoPlayerController> _videos = {};
  final Map<String, AudioPlayer> _audioPlayers = {};
  final Map<String, double> _imageAspects = {};
  bool _switching = false;
  bool _muted = false;
  int? _activeIndex;
  Timer? _ticker;
  DateTime? _tickStartWall;
  double _tickStartTime = 0;
  bool _disposed = false;

  final List<Project> _undo = [];
  final List<Project> _redo = [];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// The clip under the playhead.
  VideoClip? get activeClip {
    final i = _activeIndex;
    return i == null || i >= _project.clips.length ? null : _project.clips[i];
  }

  /// Controller of the clip under the playhead, shown in the preview.
  VideoPlayerController? get activeVideo {
    final clip = activeClip;
    if (clip == null) return null;
    final c = _videos[clip.fileName];
    return (c != null && c.value.isInitialized) ? c : null;
  }

  /// Shape (width / height) of the finished video.
  double get frameAspect {
    final chosen = _project.shape.aspect;
    if (chosen != null) return chosen;
    final first = _project.clips.firstOrNull;
    if (first == null) return 9 / 16;
    return aspectOf(first);
  }

  double aspectOf(VideoClip clip) {
    if (clip.isImage) return _imageAspects[clip.fileName] ?? 9 / 16;
    final v = _videos[clip.fileName]?.value;
    return v != null && v.isInitialized ? v.aspectRatio : 9 / 16;
  }

  VideoClip? get selectedClip => _project.clips.where((c) => c.id == selectedId).firstOrNull;
  AudioItem? get selectedAudio => _project.audio.where((a) => a.id == selectedId).firstOrNull;
  TextItem? get selectedText =>
      [..._project.texts, ..._project.captions].where((t) => t.id == selectedId).firstOrNull;

  /// The transition showing now and how strong it is.
  (ClipTransition, double) get transitionNow {
    for (final t in _project.transitions) {
      final amount = t.amountAt(_time);
      if (amount > 0) return (t.kind, amount);
    }
    return (ClipTransition.none, 0);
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
    for (final clip in _project.clips) {
      if (!clip.isImage || _imageAspects.containsKey(clip.fileName)) continue;
      try {
        _imageAspects[clip.fileName] = await MediaLibrary.imageAspect(clip.fileName);
      } catch (e) {
        debugPrint('Photo failed to load: $e');
      }
    }

    final videoFiles = {for (final c in _project.clips) if (!c.isImage) c.fileName};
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

  /// Gives the phone's video decoders back. An export needs them, and a phone only has a few.
  Future<void> releasePlayers() async {
    await pause();
    final videos = _videos.values.toList();
    final sounds = _audioPlayers.values.toList();
    _videos.clear();
    _audioPlayers.clear();
    _notify();
    for (final c in videos) {
      await c.dispose();
    }
    for (final p in sounds) {
      await p.dispose();
    }
  }

  Future<void> restorePlayers() async {
    if (_disposed) return;
    await _syncSources();
    await seek(_time);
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

  /// [muted] plays only the picture, while the voice is recorded.
  Future<void> play({bool muted = false}) async {
    if (_project.clips.isEmpty) return;
    _muted = muted;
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
    final before = activeVideo;
    _activeIndex = index;
    // Before the video is ready with the new frame, so buttons and tracks never lag behind.
    _notify();
    if (index == null) return;
    final clip = _project.clips[index];
    final video = activeVideo;
    if (before != null && before != video) await before.pause();
    if (video == null) return;
    await video.seekTo(_ms(clip.sourceAt(_time - _project.clipStarts[index])));
    _notify();
  }

  Future<void> _startClipAt(double time) async {
    final index = _project.clipIndexAt(time);
    if (index == null) return;
    _activeIndex = index;
    final clip = _project.clips[index];
    final c = _videos[clip.fileName];
    if (c == null || !c.value.isInitialized) return;
    await c.setVolume(_muted ? 0 : clip.volume);
    await c.setPlaybackSpeed(clip.speed);
    await c.seekTo(_ms(clip.sourceAt(time - _project.clipStarts[index])));
    await c.play();
  }

  void _startAudioAt(double time) {
    if (_muted) return;
    for (final item in _project.audio) {
      final p = _audioPlayers[item.id];
      if (p == null) continue;
      final local = time - item.start;
      if (local >= 0 && local < item.duration) {
        p.setVolume(item.volume);
        p.seek(_ms(item.sourceStart + local));
        p.play();
      }
    }
  }

  Future<void> _tick() async {
    if (!_playing || _tickStartWall == null || _switching) return;
    final elapsed = DateTime.now().difference(_tickStartWall!).inMilliseconds / 1000.0;
    final previous = _time;
    _time = (_tickStartTime + elapsed).clamp(0, duration).toDouble();

    // Start audio items whose start time was just passed.
    for (final item in _project.audio) {
      if (!_muted && previous < item.start && _time >= item.start) {
        final p = _audioPlayers[item.id];
        p?.setVolume(item.volume);
        p?.seek(_ms(item.sourceStart));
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
      _switching = true;
      try {
        await activeVideo?.pause();
        await _startClipAt(_time);
      } finally {
        _switching = false;
      }
      if (!_playing) {
        await activeVideo?.pause();
        return;
      }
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
    onChanged?.call(_project);
    if (reloadSources) await _syncSources();
    await seek(_time);
  }

  /// An edit made of many small steps, such as a drag or a slider: one undo step, saved at the end.
  Project? _liveBefore;

  void beginLive() {
    pause();
    _liveBefore ??= _project.copy();
  }

  void live(void Function() change) {
    beginLive();
    change();
    _notify();
  }

  Future<void> endLive({double? time}) async {
    final before = _liveBefore;
    if (before == null) return;
    _liveBefore = null;
    _undo.add(before);
    if (_undo.length > 50) _undo.removeAt(0);
    _redo.clear();
    onChanged?.call(_project);
    await seek(time ?? _time);
  }

  /// Shows one moment of a clip's file without moving the playhead, while its edge is dragged.
  Future<void> peek(VideoClip clip, double source) async {
    _activeIndex = _project.clips.indexOf(clip);
    final c = _videos[clip.fileName];
    if (c != null && c.value.isInitialized) await c.seekTo(_ms(source));
  }

  Future<void> undo() async {
    if (_undo.isEmpty) return;
    await pause();
    _redo.add(_project.copy());
    _project = _undo.removeLast();
    selectedId = null;
    onChanged?.call(_project);
    await _syncSources();
    await seek(_time);
  }

  Future<void> redo() async {
    if (_redo.isEmpty) return;
    await pause();
    _undo.add(_project.copy());
    _project = _redo.removeLast();
    selectedId = null;
    onChanged?.call(_project);
    await _syncSources();
    await seek(_time);
  }

  void select(String id) {
    selectedId = selectedId == id ? null : id;
    _notify();
  }

  void clearSelection() {
    selectedId = null;
    _notify();
  }

  void selectClipUnderPlayhead() {
    final i = _project.clipIndexAt(_time);
    if (i == null) return;
    selectedId = _project.clips[i].id;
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
      final cut = clip.sourceAt(offset);
      final second = VideoClip.fromJson({...clip.toJson(), 'id': newId()})
        ..sourceStart = cut
        ..transition = ClipTransition.none;
      p.clips[i].sourceEnd = cut;
      p.clips.insert(i + 1, second);
    }, reloadSources: false);
    selectedId = null;
    _notify();
    return true;
  }

  /// Deletes the selected clip, sound or text.
  Future<void> deleteSelected() async {
    final id = selectedId;
    if (id == null) return;
    selectedId = null;
    await _edit((p) {
      p.clips.removeWhere((c) => c.id == id);
      p.audio.removeWhere((a) => a.id == id);
      p.texts.removeWhere((t) => t.id == id);
      p.captions.removeWhere((t) => t.id == id);
    });
  }

  /// Puts a clip at [index] of the list without it, and the playhead at its start.
  Future<void> moveClip(String id, int index) async {
    final from = _project.clips.indexWhere((c) => c.id == id);
    if (from < 0) return;
    final to = index.clamp(0, _project.clips.length - 1).toInt();
    if (to == from) return;
    await _edit((p) => p.clips.insert(to, p.clips.removeAt(from)), reloadSources: false);
    await seek(_project.clipStarts[to]);
  }

  Future<void> setShape(FrameShape shape, bool fill) => _edit((p) {
        p.shape = shape;
        p.fill = fill;
      }, reloadSources: false);

  Future<void> editClip(String id, void Function(VideoClip clip) change) => _edit((p) {
        for (final clip in p.clips) {
          if (clip.id == id) change(clip);
        }
      }, reloadSources: false);

  /// Adds picked videos and photos to the end of the main track.
  Future<void> appendMedia(List<XFile> files) async {
    final clips = await MediaLibrary.importClips(files);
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
      for (final list in [p.texts, p.captions]) {
        final i = list.indexWhere((t) => t.id == updated.id);
        if (i >= 0) list[i] = updated;
      }
    }, reloadSources: false);
  }

  Future<void> deleteText(String id) {
    selectedId = id;
    return deleteSelected();
  }

  Future<void> setCaptions(List<TextItem> items) => _edit((p) => p.captions
    ..clear()
    ..addAll(items), reloadSources: false);

  // MARK: Audio

  Future<void> addAudio(XFile file, AudioKind kind, {double? at, String? title}) async {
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
    final fileTitle = dot > 0 ? file.name.substring(0, dot) : file.name;
    final item = AudioItem(kind: kind, fileName: name, name: title ?? fileTitle, start: at ?? _time, duration: seconds);
    await _edit((p) => p.audio.add(item));
  }
}
