import 'dart:async';
import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/looks.dart';
import '../models/project.dart';
import '../services/exporter.dart';
import '../services/media_library.dart';
import '../services/preview_player.dart';
import '../services/render_spec.dart';

/// Holds the project being edited, plays it back and applies edits.
///
/// Playback is native: [PreviewPlayer] gets the same description of the video as the export,
/// and gets it again after every edit that changes the picture or the sound.
class EditorController extends ChangeNotifier {
  EditorController(Project project, {this.onChanged}) : _project = project.copy();

  /// Called after every edit, to save it.
  final void Function(Project project)? onChanged;

  Project _project;
  Project get project => _project;

  final _clock = ValueNotifier<double>(0);

  /// The playhead. It changes with every frame, so it has its own listeners; listeners of the
  /// controller only hear about edits, selection and play or pause.
  ValueListenable<double> get clock => _clock;

  double get _time => _clock.value;
  set _time(double value) {
    if (!_disposed) _clock.value = value;
  }

  double get currentTime => _time;
  double get duration => _project.duration;

  bool _playing = false;
  bool get isPlaying => _playing;

  /// The selected clip, sound or text.
  String? selectedId;
  double pixelsPerSecond = 64;

  late final _player = PreviewPlayer(onError: _playerFailed);

  /// Width / height of each video and photo.
  final Map<String, double> _aspects = {};

  /// What the player shows now, as text. Null when it has to be loaded again.
  String? _loaded;
  bool _retried = false;
  Timer? _ticker;
  bool _asking = false;
  bool _disposed = false;

  final List<Project> _undo = [];
  final List<Project> _redo = [];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// The picture of the finished video, for a `Texture`. Null while the player is closed.
  int? get textureId => _player.textureId;

  /// Shape (width / height) of the finished video.
  double get frameAspect {
    final first = _project.clips.firstOrNull;
    return _project.shape.aspect ?? _aspects[first?.fileName] ?? 9 / 16;
  }

  VideoClip? get selectedClip => _project.clips.where((c) => c.id == selectedId).firstOrNull;
  AudioItem? get selectedAudio => _project.audio.where((a) => a.id == selectedId).firstOrNull;
  TextItem? get selectedText =>
      [..._project.texts, ..._project.captions].where((t) => t.id == selectedId).firstOrNull;

  List<TextItem> get visibleTexts => _project.texts.where((t) => t.isVisibleAt(_time)).toList();
  List<TextItem> get visibleCaptions => _project.captions.where((t) => t.isVisibleAt(_time)).toList();

  // MARK: Setup

  Future<void> init() => restorePlayer();

  Future<void> restorePlayer() async {
    if (_disposed) return;
    await _player.open();
    if (_disposed) return _player.close();
    _loaded = null;
    await _readAspects();
    _notify();
    await seek(_time);
  }

  /// Gives the phone's video decoders back. An export needs them, and a phone only has a few.
  Future<void> releasePlayer() async {
    await pause();
    _loaded = null;
    await _player.close();
    _notify();
  }

  Future<void> _readAspects() async {
    for (final clip in _project.clips) {
      if (_aspects.containsKey(clip.fileName)) continue;
      final aspect = await PreviewPlayer.aspect(MediaLibrary.pathFor(clip.fileName));
      if (aspect != null) _aspects[clip.fileName] = aspect;
    }
  }

  /// Gives the player [project] if it does not have it yet, and shows the moment [at].
  Future<void> _show(Project project, double at) async {
    if (_player.textureId == null || project.clips.isEmpty) return;
    final (width, height) = Exporter.outputSize(frameAspect, '720p');
    final spec = renderSpec(project, width: width, height: height);
    final text = jsonEncode(spec);
    try {
      if (text == _loaded) {
        await _player.seek(at);
      } else {
        _loaded = text;
        await _player.load(spec, at);
      }
    } catch (e) {
      _playerFailed('$e');
    }
  }

  /// One more try, because a phone can take the decoder away for a moment.
  void _playerFailed(String message) {
    debugPrint('Preview failed: $message');
    _loaded = null;
    if (_disposed) return;
    pause();
    if (_retried) return;
    _retried = true;
    Timer(const Duration(milliseconds: 500), () {
      if (!_disposed) seek(_time);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _player.close();
    _clock.dispose();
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
    await seek(_time >= duration - 0.05 ? 0 : _time);
    _playing = true;
    await _player.play(muted: muted);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
    _notify();
  }

  Future<void> pause() async {
    _playing = false;
    _ticker?.cancel();
    _ticker = null;
    await _player.pause();
    _notify();
  }

  /// Moves the playhead. Used by scrubbing too.
  Future<void> seek(double seconds) async {
    _time = seconds.clamp(0, duration > 0 ? duration : 0).toDouble();
    await _show(_project, _time);
  }

  /// The player keeps the time, so the playhead waits when the video waits.
  Future<void> _tick() async {
    if (_asking) return;
    _asking = true;
    try {
      final position = await _player.position();
      if (!_playing || position == null) return;
      final (time, ended) = position;
      _retried = false;
      _time = ended ? duration : time.clamp(0, duration).toDouble();
      if (ended) await pause();
    } finally {
      _asking = false;
    }
  }

  // MARK: Editing

  Future<void> _edit(void Function(Project p) change) async {
    await pause();
    _undo.add(_project.copy());
    if (_undo.length > 50) _undo.removeAt(0);
    _redo.clear();
    _retried = false;
    change(_project);
    onChanged?.call(_project);
    await _readAspects();
    _notify();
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
    _notify();
    await seek(time ?? _time);
  }

  /// Shows one moment of a clip's file without moving the playhead, while its edge is dragged.
  Future<void> peek(VideoClip clip, double source) {
    if (clip.isImage) return Future.value();
    final whole = VideoClip.fromJson({
      ...clip.toJson(),
      'sourceStart': 0.0,
      'sourceEnd': clip.sourceLength,
      'speed': 1.0,
      'transition': ClipTransition.none.name,
    });
    return _show(Project(name: '', clips: [whole], shape: _project.shape, fill: _project.fill), source);
  }

  Future<void> undo() async {
    if (_undo.isEmpty) return;
    await pause();
    _redo.add(_project.copy());
    _project = _undo.removeLast();
    selectedId = null;
    onChanged?.call(_project);
    await _readAspects();
    _notify();
    await seek(_time);
  }

  Future<void> redo() async {
    if (_redo.isEmpty) return;
    await pause();
    _undo.add(_project.copy());
    _project = _redo.removeLast();
    selectedId = null;
    onChanged?.call(_project);
    await _readAspects();
    _notify();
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
    });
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
      p.layers.removeWhere((l) => l.id == id);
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
    await _edit((p) => p.clips.insert(to, p.clips.removeAt(from)));
    await seek(_project.clipStarts[to]);
  }

  Future<void> setShape(FrameShape shape, bool fill) => _edit((p) {
        p.shape = shape;
        p.fill = fill;
      });

  Future<void> editClip(String id, void Function(VideoClip clip) change) => _edit((p) {
        for (final clip in p.clips) {
          if (clip.id == id) change(clip);
        }
      });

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
    await _edit((p) => p.texts.add(item));
    return item;
  }

  Future<void> updateText(TextItem updated) async {
    await _edit((p) {
      for (final list in [p.texts, p.captions]) {
        final i = list.indexWhere((t) => t.id == updated.id);
        if (i >= 0) list[i] = updated;
      }
    });
  }

  Future<void> deleteText(String id) {
    selectedId = id;
    return deleteSelected();
  }

  Future<void> setCaptions(List<TextItem> items) => _edit((p) => p.captions
    ..clear()
    ..addAll(items));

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
