import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/project.dart';
import '../services/thumbnails.dart';
import '../theme.dart';
import 'editor_controller.dart';

/// Multi-track timeline: ruler, video, voiceover, music, text and captions.
/// The playhead stays in the centre and the tracks move under it.
/// One finger scrubs, two fingers zoom, tap a clip to select it.
class Timeline extends StatefulWidget {
  const Timeline({
    super.key,
    required this.controller,
    required this.onAddVideo,
    required this.onAddAudio,
    required this.onAddText,
    required this.onEditText,
    required this.onAutoCaptions,
  });

  final EditorController controller;
  final VoidCallback onAddVideo;
  final void Function(AudioKind kind) onAddAudio;
  final VoidCallback onAddText;
  final void Function(TextItem item) onEditText;
  final VoidCallback onAutoCaptions;

  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> {
  static const _headerWidth = 44.0;
  static const _gap = 8.0;
  static const _inset = 8.0;

  double? _zoomStart;
  bool _scrubbing = false;

  EditorController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final laneWidth = math.max(0.0, constraints.maxWidth - _inset - _headerWidth - _gap);
          final pps = c.pixelsPerSecond;
          final offset = laneWidth / 2 - c.currentTime * pps;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (d) {
              _zoomStart = c.pixelsPerSecond;
              if (d.pointerCount == 1) {
                _scrubbing = true;
                c.pause();
              }
            },
            onScaleUpdate: (d) {
              if (d.pointerCount >= 2) {
                c.setZoom((_zoomStart ?? pps) * d.scale);
              } else if (_scrubbing) {
                c.seek(c.currentTime - d.focalPointDelta.dx / c.pixelsPerSecond);
              }
            },
            onScaleEnd: (_) {
              _zoomStart = null;
              _scrubbing = false;
            },
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: _inset, top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _row(16, laneWidth, const SizedBox.shrink(),
                          _Ruler(offset: offset, pps: pps, duration: c.duration)),
                      const SizedBox(height: 6),
                      _row(56, laneWidth, _CoverHeader(clip: c.project.clips.firstOrNull, label: l.cover),
                          _VideoLane(controller: c, offset: offset, pps: pps, onAdd: widget.onAddVideo, addLabel: l.addMedia)),
                      const SizedBox(height: 6),
                      _row(34, laneWidth, _TrackHeader(icon: Icons.mic, color: KadrColors.voiceStroke, label: l.voiceoverTrack),
                          _AudioLane(controller: c, kind: AudioKind.voiceover, offset: offset, pps: pps,
                              addLabel: l.addVoiceover, onAdd: () => widget.onAddAudio(AudioKind.voiceover), deleteLabel: l.delete)),
                      const SizedBox(height: 6),
                      _row(34, laneWidth, _TrackHeader(icon: Icons.music_note, color: KadrColors.musicStroke, label: l.musicTrack),
                          _AudioLane(controller: c, kind: AudioKind.music, offset: offset, pps: pps,
                              addLabel: l.addMusic, onAdd: () => widget.onAddAudio(AudioKind.music), deleteLabel: l.delete)),
                      const SizedBox(height: 6),
                      _row(30, laneWidth, _TrackHeader(icon: Icons.text_fields, color: KadrColors.textTrack, label: l.textTrack),
                          _ItemLane(
                            items: c.project.texts,
                            offset: offset,
                            pps: pps,
                            fill: KadrColors.textTrack,
                            ink: KadrColors.onTextTrack,
                            fontSize: 12,
                            emptyLabel: l.addText,
                            onEmptyTap: widget.onAddText,
                            onItemTap: widget.onEditText,
                          )),
                      const SizedBox(height: 6),
                      _row(26, laneWidth, _TrackHeader(icon: Icons.closed_caption_outlined, color: KadrColors.caption, label: l.captionsTrack),
                          _ItemLane(
                            items: c.project.captions,
                            offset: offset,
                            pps: pps,
                            fill: KadrColors.caption,
                            ink: KadrColors.onCaption,
                            fontSize: 10,
                            emptyLabel: l.autoCaptions,
                            onEmptyTap: widget.onAutoCaptions,
                            onItemTap: (_) {},
                          )),
                    ],
                  ),
                ),
                // Playhead
                Positioned(
                  left: _inset + _headerWidth + _gap + laneWidth / 2 - 1,
                  top: 20,
                  bottom: 4,
                  child: IgnorePointer(
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(1),
                        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 2)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _row(double height, double laneWidth, Widget header, Widget lane) {
    return SizedBox(
      height: height,
      child: Row(
        children: [
          SizedBox(width: _headerWidth, height: height, child: header),
          const SizedBox(width: _gap),
          SizedBox(width: laneWidth, height: height, child: ClipRect(child: lane)),
        ],
      ),
    );
  }
}

// MARK: - Headers

class _TrackHeader extends StatelessWidget {
  const _TrackHeader({required this.icon, required this.color, required this.label});

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Container(
        decoration: BoxDecoration(color: KadrColors.surface, borderRadius: BorderRadius.circular(8)),
        alignment: Alignment.center,
        child: Icon(icon, size: 17, color: color),
      ),
    );
  }
}

class _CoverHeader extends StatelessWidget {
  const _CoverHeader({required this.clip, required this.label});

  final VideoClip? clip;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: KadrColors.surface),
          if (clip != null)
            Opacity(opacity: 0.45, child: _Frame(fileName: clip!.fileName, seconds: clip!.sourceStart + 0.2)),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.edit, size: 14, color: KadrColors.text),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 9, color: KadrColors.text)),
            ],
          ),
        ],
      ),
    );
  }
}

// MARK: - Ruler

class _Ruler extends StatelessWidget {
  const _Ruler({required this.offset, required this.pps, required this.duration});

  final double offset;
  final double pps;
  final double duration;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _RulerPainter(offset, pps, duration), size: Size.infinite);
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.offset, this.pps, this.duration);

  final double offset;
  final double pps;
  final double duration;

  @override
  void paint(Canvas canvas, Size size) {
    final step = pps >= 90 ? 1.0 : (pps >= 40 ? 2.0 : 5.0);
    final firstVisible = math.max(0.0, -offset / pps);
    var t = (firstVisible / step).floorToDouble() * step;
    final dot = Paint()..color = KadrColors.textMuted;
    while (t <= duration + step) {
      final x = offset + t * pps;
      if (x > size.width + 30) break;
      final tp = TextPainter(
        text: TextSpan(
          text: timecode(t),
          style: const TextStyle(fontSize: 10, color: KadrColors.textMuted, fontFeatures: [FontFeature.tabularFigures()]),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, (size.height - tp.height) / 2));
      canvas.drawCircle(Offset(x + step / 2 * pps, size.height / 2), 1.5, dot);
      t += step;
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.offset != offset || old.pps != pps || old.duration != duration;
}

// MARK: - Video lane

class _VideoLane extends StatelessWidget {
  const _VideoLane({
    required this.controller,
    required this.offset,
    required this.pps,
    required this.onAdd,
    required this.addLabel,
  });

  final EditorController controller;
  final double offset;
  final double pps;
  final VoidCallback onAdd;
  final String addLabel;

  @override
  Widget build(BuildContext context) {
    final clips = controller.project.clips;
    final starts = controller.project.clipStarts;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < clips.length; i++)
          Positioned(
            left: offset + starts[i] * pps,
            top: 0,
            bottom: 0,
            width: math.max(4.0, clips[i].duration * pps - 2),
            child: GestureDetector(
              onTap: () => controller.select(clips[i]),
              child: _ClipStrip(
                clip: clips[i],
                width: math.max(4.0, clips[i].duration * pps - 2),
                selected: controller.selectedClipId == clips[i].id,
              ),
            ),
          ),
        Positioned(
          right: 10,
          top: 8,
          child: Tooltip(
            message: addLabel,
            child: Material(
              color: KadrColors.text,
              borderRadius: BorderRadius.circular(10),
              elevation: 6,
              shadowColor: KadrColors.bg,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onAdd,
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.add, color: KadrColors.onAccent, size: 24),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One clip on the video track: a strip of frames, with handles when selected.
class _ClipStrip extends StatelessWidget {
  const _ClipStrip({required this.clip, required this.width, required this.selected});

  final VideoClip clip;
  final double width;
  final bool selected;

  static const _frameWidth = 32.0;

  @override
  Widget build(BuildContext context) {
    final count = (width / _frameWidth).ceil().clamp(1, 80);

    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            maxWidth: count * _frameWidth,
            child: Row(
              children: [
                for (var i = 0; i < count; i++)
                  SizedBox(
                    width: _frameWidth,
                    height: 56,
                    child: _Frame(
                      fileName: clip.fileName,
                      seconds: clip.sourceStart + clip.duration * (i + 0.5) / count,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (selected) ...[
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 2),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
          const Positioned(left: 0, top: 0, bottom: 0, child: _Handle(left: true)),
          const Positioned(right: 0, top: 0, bottom: 0, child: _Handle(left: false)),
          Positioned(
            left: 14,
            top: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(4)),
              child: Text(
                '${clip.duration.toStringAsFixed(1)}s',
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle({required this.left});

  final bool left;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.horizontal(
          left: Radius.circular(left ? 6 : 0),
          right: Radius.circular(left ? 0 : 6),
        ),
      ),
      alignment: Alignment.center,
      child: Container(width: 2, height: 16, color: KadrColors.bg),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.fileName, required this.seconds});

  final String fileName;
  final double seconds;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: Thumbnails.frame(fileName, seconds),
      builder: (context, snap) {
        final file = snap.data;
        if (file == null) return const ColoredBox(color: KadrColors.surface);
        return Image.file(file, fit: BoxFit.cover, gaplessPlayback: true);
      },
    );
  }
}

// MARK: - Audio lanes

class _AudioLane extends StatelessWidget {
  const _AudioLane({
    required this.controller,
    required this.kind,
    required this.offset,
    required this.pps,
    required this.addLabel,
    required this.onAdd,
    required this.deleteLabel,
  });

  final EditorController controller;
  final AudioKind kind;
  final double offset;
  final double pps;
  final String addLabel;
  final VoidCallback onAdd;
  final String deleteLabel;

  @override
  Widget build(BuildContext context) {
    final items = controller.project.audio.where((a) => a.kind == kind).toList();
    final music = kind == AudioKind.music;
    final fill = music ? KadrColors.musicFill : KadrColors.voiceFill;
    final stroke = music ? KadrColors.musicStroke : KadrColors.voiceStroke;
    final label = music ? KadrColors.musicLabel : KadrColors.voiceLabel;

    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(color: KadrColors.lane, borderRadius: BorderRadius.circular(6)),
          ),
        ),
        for (final item in items)
          Positioned(
            left: offset + item.start * pps,
            top: 0,
            bottom: 0,
            width: math.max(4.0, item.duration * pps),
            child: GestureDetector(
              onLongPress: () => _confirmDelete(context, item),
              child: _AudioBlock(item: item, fill: fill, stroke: stroke, labelColor: label),
            ),
          ),
        if (items.isEmpty) _AddChip(label: addLabel, color: stroke, onTap: onAdd),
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context, AudioItem item) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
          title: Text(deleteLabel, style: const TextStyle(color: Colors.redAccent)),
          onTap: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (ok == true) await controller.deleteAudio(item.id);
  }
}

class _AudioBlock extends StatelessWidget {
  const _AudioBlock({required this.item, required this.fill, required this.stroke, required this.labelColor});

  final AudioItem item;
  final Color fill;
  final Color stroke;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: stroke.withValues(alpha: 0.45)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: CustomPaint(painter: _WaveformPainter(item.id.hashCode, stroke)),
              ),
            ),
            Positioned(
              left: 3,
              top: 3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(4)),
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: labelColor),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Simple bar waveform with a fixed pattern per item, until real audio levels are read.
class _WaveformPainter extends CustomPainter {
  _WaveformPainter(this.seed, this.color);

  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final random = math.Random(seed);
    for (var x = 2.0; x < size.width; x += 5) {
      final h = math.max(2.0, size.height * (0.2 + 0.8 * random.nextDouble()));
      canvas.drawLine(Offset(x, size.height / 2 - h / 2), Offset(x, size.height / 2 + h / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) => old.seed != seed || old.color != color;
}

// MARK: - Text and caption lanes

class _ItemLane extends StatelessWidget {
  const _ItemLane({
    required this.items,
    required this.offset,
    required this.pps,
    required this.fill,
    required this.ink,
    required this.fontSize,
    required this.emptyLabel,
    required this.onEmptyTap,
    required this.onItemTap,
  });

  final List<TextItem> items;
  final double offset;
  final double pps;
  final Color fill;
  final Color ink;
  final double fontSize;
  final String emptyLabel;
  final VoidCallback onEmptyTap;
  final void Function(TextItem) onItemTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(color: KadrColors.lane, borderRadius: BorderRadius.circular(6)),
          ),
        ),
        for (final item in items)
          Positioned(
            left: offset + item.start * pps,
            top: 0,
            bottom: 0,
            width: math.max(4.0, item.duration * pps - 2),
            child: GestureDetector(
              onTap: () => onItemTap(item),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: AlignmentDirectional.centerStart,
                decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  item.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: _directionOf(item.text),
                  style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, color: ink),
                ),
              ),
            ),
          ),
        if (items.isEmpty) _AddChip(label: emptyLabel, color: fill, onTap: onEmptyTap),
      ],
    );
  }
}

TextDirection _directionOf(String text) {
  final arabic = RegExp(r'[\u0600-\u06FF]');
  return arabic.hasMatch(text) ? TextDirection.rtl : TextDirection.ltr;
}

/// "+ Add ..." chip shown inside an empty track.
class _AddChip extends StatelessWidget {
  const _AddChip({required this.label, required this.color, required this.onTap});

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      top: 0,
      bottom: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Icon(Icons.add, size: 13, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                textDirection: _directionOf(label),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
