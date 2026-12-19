import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../l10n/app_localizations.dart';
import '../models/project.dart';
import '../services/project_store.dart';
import '../theme.dart';
import 'editor_controller.dart';
import 'editor_toolbar.dart';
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
  late final EditorController c = EditorController(widget.project);
  String _resolution = '1080p';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    c.init().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    widget.store.save(c.project);
    c.dispose();
    super.dispose();
  }

  void _comingSoon() {
    final l = AppLocalizations.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l.comingSoon), duration: const Duration(seconds: 1)));
  }

  Future<void> _addVideos() async {
    final files = await ImagePicker().pickMultiVideo();
    if (files.isEmpty) return;
    await c.appendVideos(files);
  }

  Future<void> _addAudio(AudioKind kind) async {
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
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            return Column(
              children: [
                _topBar(l),
                _preview(l),
                _transport(l),
                Expanded(
                  child: Timeline(
                    controller: c,
                    onAddVideo: _addVideos,
                    onAddAudio: _addAudio,
                    onAddText: _addText,
                    onEditText: _editText,
                    onAutoCaptions: _comingSoon,
                  ),
                ),
                EditorToolbar(
                  controller: c,
                  onSplit: _split,
                  onAddAudio: _addAudio,
                  onAddText: _addText,
                  onComingSoon: _comingSoon,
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
              icon: const Icon(Icons.close, color: KadrColors.text),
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
                    Text(_resolution, style: const TextStyle(fontSize: 13, color: KadrColors.text)),
                    const Icon(Icons.expand_more, size: 16, color: KadrColors.text),
                  ],
                ),
              ),
            ),
            const Spacer(),
            FilledButton(
              onPressed: _comingSoon,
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
    final video = c.activeVideo;
    return GestureDetector(
      onTap: c.togglePlay,
      child: Container(
        height: 330,
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (video != null)
              Center(
                child: AspectRatio(
                  aspectRatio: video.value.aspectRatio,
                  child: VideoPlayer(video),
                ),
              )
            else if (_ready && c.project.clips.isEmpty)
              Text(l.addVideoToStart, style: const TextStyle(color: KadrColors.textSecondary))
            else if (!_ready)
              const CircularProgressIndicator(color: KadrColors.accent),
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
                  child: Column(
                    children: [
                      for (final t in c.visibleTexts) _overlayText(t.text, 22),
                      const Spacer(),
                      for (final t in c.visibleCaptions) _overlayText(t.text, 17),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _overlayText(String text, double size) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        shadows: const [Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1))],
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
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: timecode(c.currentTime), style: const TextStyle(color: KadrColors.text)),
                      TextSpan(text: ' / ${timecode(c.duration)}', style: const TextStyle(color: KadrColors.textSecondary)),
                    ]),
                    style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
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
  late final TextEditingController _text = TextEditingController(text: widget.item.text);
  late double _duration = widget.item.duration;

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
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: l.delete,
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    onPressed: () => Navigator.pop(context, _TextEditResult(delete: true)),
                  ),
                  Expanded(
                    child: Text(l.text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    tooltip: l.done,
                    icon: const Icon(Icons.check, color: KadrColors.accent),
                    onPressed: () => Navigator.pop(
                      context,
                      _TextEditResult(
                        item: TextItem(id: widget.item.id, text: _text.text, start: widget.item.start, duration: _duration),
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
                  Text(l.duration, style: const TextStyle(color: KadrColors.textSecondary)),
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
