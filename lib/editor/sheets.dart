import 'dart:async';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../l10n/app_localizations.dart';
import '../models/looks.dart';
import '../models/project.dart';
import '../services/thumbnails.dart';
import '../theme.dart';
import 'editor_controller.dart';

/// Opens a sheet that leaves the preview uncovered, so changes can be seen.
Future<T?> showToolSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      barrierColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      );
}

/// A slider that changes the project while it moves. The caller ends the live edit.
class SliderSheet extends StatefulWidget {
  const SliderSheet({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.format,
    required this.onChanged,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double) format;
  final void Function(double) onChanged;

  @override
  State<SliderSheet> createState() => _SliderSheetState();
}

class _SliderSheetState extends State<SliderSheet> {
  late double _value = widget.value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Title(widget.title),
        Row(
          children: [
            Expanded(
              child: Slider(
                value: _value.clamp(widget.min, widget.max).toDouble(),
                min: widget.min,
                max: widget.max,
                divisions: widget.divisions,
                onChanged: (v) {
                  setState(() => _value = v);
                  widget.onChanged(v);
                },
              ),
            ),
            SizedBox(width: 52, child: Text(widget.format(_value), textAlign: TextAlign.center)),
          ],
        ),
      ],
    );
  }
}

/// A row of choices with a picture each. Tapping one applies it at once.
class ChoiceSheet<T> extends StatefulWidget {
  const ChoiceSheet({
    super.key,
    required this.title,
    required this.values,
    required this.selected,
    required this.label,
    required this.picture,
    required this.onSelected,
    this.footer,
  });

  final String title;
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final Widget Function(T) picture;
  final void Function(T) onSelected;
  final Widget? footer;

  @override
  State<ChoiceSheet<T>> createState() => _ChoiceSheetState<T>();
}

class _ChoiceSheetState<T> extends State<ChoiceSheet<T>> {
  late T _selected = widget.selected;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Title(widget.title),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final v in widget.values)
                Semantics(
                  button: true,
                  selected: v == _selected,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => _selected = v);
                      widget.onSelected(v);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Column(
                        children: [
                          Container(
                            width: 62,
                            height: 62,
                            clipBehavior: Clip.antiAlias,
                            foregroundDecoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: v == _selected ? KadrColors.accent : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                            decoration: BoxDecoration(color: KadrColors.surface, borderRadius: BorderRadius.circular(12)),
                            alignment: Alignment.center,
                            child: widget.picture(v),
                          ),
                          const SizedBox(height: 6),
                          Text(widget.label(v), style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        ?widget.footer,
      ],
    );
  }
}

Future<void> showFilterSheet(BuildContext context, EditorController c, VideoClip clip) {
  final l = AppLocalizations.of(context);
  return showToolSheet(
    context,
    ChoiceSheet<Look>(
      title: l.filter,
      values: Look.values,
      selected: clip.look,
      label: (v) => switch (v) {
        Look.none => l.lookNone,
        Look.vivid => l.lookVivid,
        Look.warm => l.lookWarm,
        Look.cool => l.lookCool,
        Look.mono => l.lookMono,
        Look.vintage => l.lookVintage,
        Look.drama => l.lookDrama,
      },
      picture: (v) => ColorFiltered(
        colorFilter: ColorFilter.matrix(v.flutterMatrix),
        child: FutureBuilder<File?>(
          future: Thumbnails.frame(clip.fileName, clip.sourceStart + 0.2),
          builder: (_, snap) => snap.data == null
              ? const SizedBox.expand()
              : Image.file(snap.data!, width: 62, height: 62, fit: BoxFit.cover, cacheWidth: 200),
        ),
      ),
      onSelected: (v) => c.editClip(clip.id, (x) => x.look = v),
    ),
  );
}

Future<void> showTransitionSheet(BuildContext context, EditorController c, VideoClip clip) {
  final l = AppLocalizations.of(context);
  return showToolSheet(
    context,
    ChoiceSheet<ClipTransition>(
      title: l.transition,
      values: ClipTransition.values,
      selected: clip.transition,
      label: (v) => switch (v) {
        ClipTransition.none => l.transitionNone,
        ClipTransition.fade => l.transitionFade,
        ClipTransition.flash => l.transitionFlash,
        ClipTransition.zoom => l.transitionZoom,
      },
      picture: (v) => Icon(switch (v) {
        ClipTransition.none => Icons.block,
        ClipTransition.fade => Icons.gradient,
        ClipTransition.flash => Icons.flash_on,
        ClipTransition.zoom => Icons.zoom_in,
      }),
      onSelected: (v) => c.editClip(clip.id, (x) => x.transition = v),
    ),
  );
}

Future<void> showFormatSheet(BuildContext context, EditorController c) {
  final l = AppLocalizations.of(context);
  var fill = c.project.fill;
  return showToolSheet(
    context,
    ChoiceSheet<FrameShape>(
      title: l.format,
      values: FrameShape.values,
      selected: c.project.shape,
      label: (v) => switch (v) {
        FrameShape.original => l.shapeOriginal,
        FrameShape.portrait => '9:16',
        FrameShape.square => '1:1',
        FrameShape.landscape => '16:9',
        FrameShape.feed => '4:5',
      },
      picture: (v) => v.aspect == null
          ? const Icon(Icons.crop_free)
          : SizedBox(
              width: 34,
              height: 34,
              child: Center(
                child: AspectRatio(
                  aspectRatio: v.aspect!,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: KadrColors.text, width: 2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
      onSelected: (v) => c.setShape(v, fill),
      footer: StatefulBuilder(
        builder: (context, setState) => SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          title: Text(l.fillFrame, style: const TextStyle(fontSize: 14)),
          subtitle: Text(l.fillFrameHint, style: const TextStyle(fontSize: 12, color: KadrColors.textSecondary)),
          value: fill,
          onChanged: (v) {
            setState(() => fill = v);
            c.setShape(c.project.shape, v);
          },
        ),
      ),
    ),
  );
}

/// Records the voice while the video plays without sound. Returns the file.
class RecordSheet extends StatefulWidget {
  const RecordSheet({super.key, required this.controller});

  final EditorController controller;

  @override
  State<RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<RecordSheet> {
  final _recorder = AudioRecorder();
  final _watch = Stopwatch();
  Timer? _timer;
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.pause();
    // Closed while recording: nothing is kept.
    if (_done) {
      _recorder.dispose();
    } else {
      _recorder.cancel().whenComplete(_recorder.dispose);
    }
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_busy) return;
    _busy = true;
    final l = AppLocalizations.of(context);
    try {
      if (_watch.isRunning) {
        _watch.stop();
        await widget.controller.pause();
        final path = await _recorder.stop();
        _done = true;
        if (mounted) Navigator.pop(context, path == null ? null : XFile(path));
        return;
      }
      if (!await _recorder.hasPermission()) {
        if (mounted) setState(() => _error = l.micDenied);
        return;
      }
      final temp = await getTemporaryDirectory();
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          numChannels: 1,
          // The video that plays along would otherwise pause the recording at once.
          audioInterruption: AudioInterruptionMode.none,
        ),
        path: '${temp.path}/voice_${newId()}.m4a',
      );
      _watch.start();
      await widget.controller.play(muted: true);
      if (!mounted) return;
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => setState(() {}));
      setState(() => _error = null);
    } catch (e) {
      debugPrint('Recording failed: $e');
      _watch.stop();
      if (mounted) setState(() => _error = l.recordFailed);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final on = _watch.isRunning;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Title(l.recordVoice),
        Text(timecode(_watch.elapsedMilliseconds / 1000), style: const TextStyle(fontSize: 28)),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _toggle,
          style: FilledButton.styleFrom(
            backgroundColor: on ? Colors.redAccent : KadrColors.accent,
            foregroundColor: on ? Colors.white : KadrColors.onAccent,
          ),
          icon: Icon(on ? Icons.stop : Icons.mic),
          label: Text(on ? l.stopRecording : l.startRecording),
        ),
        const SizedBox(height: 10),
        Text(
          _error ?? l.recordHint,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _error == null ? KadrColors.textSecondary : Colors.redAccent),
        ),
      ],
    );
  }
}
