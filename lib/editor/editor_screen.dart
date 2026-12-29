import 'dart:async';

import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_localizations.dart';
import '../models/project.dart';
import '../services/exporter.dart';
import '../services/project_store.dart';
import '../theme.dart';
import 'captions_sheet.dart';
import 'editor_controller.dart';
import 'editor_toolbar.dart';
import 'preview.dart';
import 'sheets.dart';
import 'timeline.dart';

/// The main editor: preview on top, multi-track timeline in the middle, tools at the bottom.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.project, required this.store});

  final Project project;
  final ProjectStore store;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final EditorController c = EditorController(widget.project, onChanged: widget.store.save);
  String _resolution = '1080p';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    c.init().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  /// The phone takes the player away in the background, so it must not seem to play on.
  late final _lifecycle = AppLifecycleListener(onHide: c.pause);

  @override
  void dispose() {
    _lifecycle.dispose();
    c.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    final l = AppLocalizations.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final aspect = c.frameAspect;
    await c.releasePlayer();
    if (!mounted) return;

    final exporter = Exporter();
    final progress = ValueNotifier<double>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ExportDialog(progress: progress, onCancel: exporter.cancel),
    );
    String? saved;
    String? message;
    try {
      saved = await exporter.run(
        c.project,
        aspect: aspect,
        resolution: _resolution,
        onProgress: (v) => progress.value = v,
      );
    } on ExportCancelled {
      message = null;
    } on PhotosDenied {
      message = l.photosDenied;
    } catch (e) {
      debugPrint('Export failed: $e');
      // The reason is shown too, so a failure on someone's phone can be understood.
      final reason = e is PlatformException ? e.message : '$e';
      message = '${l.exportFailed}\n$reason';
    }
    navigator.pop();
    unawaited(c.restorePlayer());
    if (!mounted) return;
    if (saved != null) {
      await showModalBottomSheet<void>(context: context, builder: (_) => _SavedSheet(path: saved!));
    } else if (message != null) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: KadrColors.surface,
          content: SelectableText(message!),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l.close))],
        ),
      );
    }
  }

  Future<void> _addVideos() async {
    final files = await ImagePicker().pickMultipleMedia(requestFullMetadata: false);
    if (files.isEmpty) return;
    setState(() => _ready = false);
    await c.appendMedia(files);
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _addAudio(AudioKind kind) async {
    final l = AppLocalizations.of(context);
    if (kind == AudioKind.voiceover) {
      final record = await showModalBottomSheet<bool>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.mic, color: KadrColors.voiceStroke),
                title: Text(l.recordVoice),
                onTap: () => Navigator.pop(context, true),
              ),
              ListTile(
                leading: const Icon(Icons.audio_file_outlined),
                title: Text(l.chooseFile),
                onTap: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      );
      if (record == null || !mounted) return;
      if (record) {
        final start = c.currentTime >= c.duration - 0.05 ? 0.0 : c.currentTime;
        final voice = await showToolSheet<XFile>(context, RecordSheet(controller: c));
        if (voice != null) await c.addAudio(voice, kind, at: start, title: l.recording);
        return;
      }
    }
    final picked = await FilePicker.pickFiles(type: FileType.audio);
    if (picked.isEmpty) return;
    await c.addAudio(picked.first.xFile, kind);
  }

  Future<void> _addText() async {
    final l = AppLocalizations.of(context);
    final item = await c.addText(l.text);
    if (mounted) await _editText(item);
  }

  Future<void> _editText(TextItem item) async {
    final result = await showModalBottomSheet<_TextEditResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TextEditSheet(item: item),
    );
    if (result == null) return;
    if (result.delete) {
      await c.deleteText(item.id);
    } else if (result.item != null) {
      await c.updateText(result.item!);
    }
  }

  /// Volume of the selected clip or sound.
  Future<void> _volume() async {
    final clip = c.selectedClip;
    final audio = c.selectedAudio;
    if (clip == null && audio == null) return;
    await showToolSheet<void>(
      context,
      SliderSheet(
        title: AppLocalizations.of(context).volume,
        value: clip?.volume ?? audio!.volume,
        min: 0,
        max: 1,
        divisions: 20,
        format: (v) => '${(v * 100).round()}%',
        onChanged: (v) => c.live(() => clip != null ? clip.volume = v : audio!.volume = v),
      ),
    );
    await c.endLive();
  }

  Future<void> _speed(VideoClip clip) async {
    await showToolSheet<void>(
      context,
      SliderSheet(
        title: AppLocalizations.of(context).speed,
        value: clip.speed,
        min: 0.25,
        max: 4,
        divisions: 15,
        format: (v) => '${v}x',
        onChanged: (v) => c.live(() => clip.speed = v),
      ),
    );
    await c.endLive();
  }

  Future<void> _transition(VideoClip clip) async {
    if (c.project.clips.indexOf(clip) == 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).transitionFirst)));
      return;
    }
    await showTransitionSheet(context, c, clip);
  }

  Future<void> _captions() async {
    if (c.project.clips.isEmpty) return;
    await showToolSheet<void>(context, CaptionsSheet(controller: c));
  }

  Future<void> _split() async {
    final ok = await c.splitAtPlayhead();
    if (!ok && mounted) {
      final l = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.cannotSplit)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: KadrColors.bg,
      // The keyboard only opens over the text sheet, which moves up by itself.
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            return Column(
              children: [
                _topBar(l),
                Expanded(child: _preview(l)),
                _transport(l),
                SizedBox(
                  height: Timeline.height,
                  child: Timeline(
                    controller: c,
                    onAddVideo: _addVideos,
                    onAddAudio: _addAudio,
                    onAddText: _addText,
                    onEditText: _editText,
                    onAddCaptions: _captions,
                  ),
                ),
                EditorToolbar(
                  controller: c,
                  onSplit: _split,
                  onAddAudio: _addAudio,
                  onAddText: _addText,
                  onEditText: _editText,
                  onCaptions: _captions,
                  onFormat: () => showFormatSheet(context, c),
                  onVolume: _volume,
                  onSpeed: _speed,
                  onFilter: (clip) => showFilterSheet(context, c, clip),
                  onTransition: _transition,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _topBar(AppLocalizations l) {
    return SizedBox(
      height: 50,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            IconButton(
              tooltip: l.close,
              icon: Icon(Icons.close, color: KadrColors.text),
              onPressed: () => Navigator.of(context).pop(),
            ),
            const Spacer(),
            PopupMenuButton<String>(
              initialValue: _resolution,
              color: KadrColors.surface,
              onSelected: (v) => setState(() => _resolution = v),
              itemBuilder: (_) => [
                for (final r in const ['720p', '1080p', '2K', '4K']) PopupMenuItem(value: r, child: Text(r)),
              ],
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: KadrColors.surface, borderRadius: BorderRadius.circular(8)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_resolution, style: TextStyle(fontSize: 13, color: KadrColors.text)),
                    Icon(Icons.expand_more, size: 16, color: KadrColors.text),
                  ],
                ),
              ),
            ),
            const Spacer(),
            FilledButton(
              onPressed: _ready && c.project.clips.isNotEmpty ? _export : null,
              style: FilledButton.styleFrom(
                backgroundColor: KadrColors.accent,
                foregroundColor: KadrColors.onAccent,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
              child: Text(l.export, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview(AppLocalizations l) {
    return ColoredBox(
      color: KadrColors.stage,
      child: Center(
        child: !_ready
            ? CircularProgressIndicator(color: KadrColors.accent)
            : c.project.clips.isEmpty
                ? Text(l.addVideoToStart, style: TextStyle(color: KadrColors.textSecondary))
                : Preview(controller: c),
      ),
    );
  }

  Widget _transport(AppLocalizations l) {
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Row(
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: ValueListenableBuilder(
                    valueListenable: c.clock,
                    builder: (context, time, _) => Text.rich(
                    TextSpan(children: [
                      TextSpan(text: timecode(time), style: TextStyle(color: KadrColors.text)),
                      TextSpan(text: ' / ${timecode(c.duration)}', style: TextStyle(color: KadrColors.textSecondary)),
                    ]),
                    style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: l.undo,
                  onPressed: c.canUndo ? c.undo : null,
                  icon: const Icon(Icons.undo),
                  color: KadrColors.text,
                  disabledColor: KadrColors.textMuted,
                ),
                IconButton(
                  tooltip: l.redo,
                  onPressed: c.canRedo ? c.redo : null,
                  icon: const Icon(Icons.redo),
                  color: KadrColors.text,
                  disabledColor: KadrColors.textMuted,
                ),
              ],
            ),
            IconButton(
              tooltip: c.isPlaying ? l.pause : l.play,
              onPressed: c.togglePlay,
              iconSize: 30,
              icon: Icon(c.isPlaying ? Icons.pause : Icons.play_arrow, color: KadrColors.text),
            ),
          ],
        ),
      ),
    );
  }
}

/// Progress and a cancel button while the video is exported.
class _ExportDialog extends StatelessWidget {
  const _ExportDialog({required this.progress, required this.onCancel});

  final ValueNotifier<double> progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: KadrColors.surface,
        title: Text(l.exporting, style: const TextStyle(fontSize: 17)),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: v > 0 ? v : null, color: KadrColors.accent),
              const SizedBox(height: 10),
              Text('${(v * 100).round()}%'),
            ],
          ),
        ),
        actions: [TextButton(onPressed: onCancel, child: Text(l.cancel))],
      ),
    );
  }
}

/// Shown when the video is in the gallery.
class _SavedSheet extends StatelessWidget {
  const _SavedSheet({required this.path});

  final String path;

  Future<void> _share(BuildContext context) async {
    // An iPad opens the share window next to this place.
    final box = context.findRenderObject()! as RenderBox;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(path, mimeType: 'video/mp4')],
      sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, color: KadrColors.accent, size: 44),
            const SizedBox(height: 10),
            Text(l.exportSaved, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Builder(
                  builder: (context) => FilledButton.icon(
                    onPressed: () => _share(context),
                    icon: const Icon(Icons.ios_share, size: 18),
                    label: Text(l.share),
                  ),
                ),
                const SizedBox(width: 12),
                TextButton(onPressed: () => Navigator.pop(context), child: Text(l.done)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TextEditResult {
  _TextEditResult({this.item, this.delete = false});

  final TextItem? item;
  final bool delete;
}

/// Bottom sheet to edit or delete a text item.
class _TextEditSheet extends StatefulWidget {
  const _TextEditSheet({required this.item});

  final TextItem item;

  @override
  State<_TextEditSheet> createState() => _TextEditSheetState();
}

class _TextEditSheetState extends State<_TextEditSheet> {
  late final TextEditingController _text = TextEditingController(text: widget.item.text)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.item.text.length);
  late double _duration = widget.item.duration;
  late double _size = widget.item.size;
  late int _color = widget.item.color;
  late bool _boxed = widget.item.boxed;

  static const _colors = [0xFFFFFFFF, 0xFF000000, 0xFFFFD60A, 0xFFFF9F0A, 0xFFFF453A, 0xFFFF85BF, 0xFFB9A6FF, 0xFF64D2FF, 0xFF30D158];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        // On a small phone the keyboard leaves too little room for everything.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: l.delete,
                    icon: Icon(Icons.delete_outline, color: KadrColors.danger),
                    onPressed: () => Navigator.pop(context, _TextEditResult(delete: true)),
                  ),
                  Expanded(
                    child: Text(l.text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    tooltip: l.done,
                    icon: Icon(Icons.check, color: KadrColors.accent),
                    onPressed: () => Navigator.pop(
                      context,
                      _TextEditResult(
                        item: TextItem.fromJson(widget.item.toJson())
                          ..text = _text.text
                          ..duration = _duration
                          ..size = _size
                          ..color = _color
                          ..boxed = _boxed,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                autofocus: true,
                minLines: 1,
                maxLines: 3,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: KadrColors.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final color in _colors)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: color == _color,
                        label: l.color,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _color = color),
                          child: Center(
                            child: Container(
                              width: 28,
                              height: 28,
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: Color(color),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: color == _color ? KadrColors.accent : KadrColors.line,
                                  width: color == _color ? 3 : 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.textBox, style: TextStyle(fontSize: 14, color: KadrColors.textSecondary)),
                value: _boxed,
                onChanged: (v) => setState(() => _boxed = v),
              ),
              Row(
                children: [
                  Text(l.size, style: TextStyle(color: KadrColors.textSecondary)),
                  Expanded(
                    child: Slider(
                      value: _size.clamp(TextItem.minSize, TextItem.maxSize).toDouble(),
                      min: TextItem.minSize,
                      max: TextItem.maxSize,
                      onChanged: (v) => setState(() => _size = v),
                    ),
                  ),
                  Text('${(_size * 100).round()}%'),
                ],
              ),
              Row(
                children: [
                  Text(l.duration, style: TextStyle(color: KadrColors.textSecondary)),
                  Expanded(
                    child: Slider(
                      value: _duration.clamp(0.5, 10),
                      min: 0.5,
                      max: 10,
                      divisions: 19,
                      onChanged: (v) => setState(() => _duration = v),
                    ),
                  ),
                  Text('${_duration.toStringAsFixed(1)}s'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
