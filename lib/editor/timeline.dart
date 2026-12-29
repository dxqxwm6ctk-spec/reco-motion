import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/looks.dart';
import '../models/project.dart';
import '../services/thumbnails.dart';
import '../theme.dart';
import 'editor_controller.dart';

/// Multi-track timeline: ruler, video, voiceover, music, text and captions.
/// The playhead stays in the centre and the tracks move under it.
/// One finger scrubs, two fingers zoom, tap an item to select it. A selected item has
/// handles to cut its ends; a selected sound or text can be dragged, and any clip can be
/// held and dragged to another place in the order.
class Timeline extends StatefulWidget {
  const Timeline({
    super.key,
    required this.controller,
    required this.onAddVideo,
    required this.onAddAudio,
    required this.onAddText,
    required this.onEditText,
    required this.onAddCaptions,
  });

  final EditorController controller;
  final VoidCallback onAddVideo;
  final void Function(AudioKind kind) onAddAudio;
  final VoidCallback onAddText;
  final void Function(TextItem item) onEditText;
  final VoidCallback onAddCaptions;

  /// Height of all tracks together.
  static const height = 236.0;

  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> with SingleTickerProviderStateMixin {
  static const _headerWidth = 44.0;
  static const _gap = 8.0;
  static const _inset = 8.0;

  double? _zoomStart;
  bool _scrubbing = false;

  /// Lets the tracks slide on after a quick swipe. Its value is the playhead in pixels.
  late final _slide = AnimationController.unbounded(vsync: this)..addListener(_slid);

  EditorController get c => widget.controller;

  void _slid() {
    if (!_slide.isAnimating) return;
    final time = _slide.value / c.pixelsPerSecond;
    if (c.isPlaying || time < 0 || time > c.duration) _slide.stop();
    if (!c.isPlaying) c.seek(time);
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final laneWidth = math.max(0.0, constraints.maxWidth - _inset - _headerWidth - _gap);
          final pps = c.pixelsPerSecond;
          // Where time 0 is when the playhead is there. The tracks are built once around it and only
          // moved afterwards, so scrolling builds nothing again.
          final offset = laneWidth / 2;
          final length = [
            c.duration,
            for (final a in c.project.audio) a.start + a.duration,
            for (final t in [...c.project.texts, ...c.project.captions]) t.start + t.duration,
          ].reduce(math.max);
          Widget moving(Widget child) => _Moving(clock: c.clock, pps: pps, width: laneWidth + length * pps, child: child);

          return Listener(
            onPointerDown: (_) => _slide.stop(),
            child: GestureDetector(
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
            onScaleEnd: (d) {
              _zoomStart = null;
              final speed = -d.velocity.pixelsPerSecond.dx;
              if (_scrubbing && d.pointerCount == 0 && speed.abs() > 100) {
                _slide.animateWith(ClampingScrollSimulation(position: c.currentTime * c.pixelsPerSecond, velocity: speed));
              }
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
                          _Ruler(clock: c.clock, offset: offset, pps: pps, duration: c.duration)),
                      const SizedBox(height: 6),
                      _row(56, laneWidth, _CoverHeader(clip: c.project.clips.firstOrNull),
                          _VideoLane(controller: c, moving: moving, laneWidth: laneWidth, pps: pps, onAdd: widget.onAddVideo, addLabel: l.addMedia)),
                      const SizedBox(height: 6),
                      _row(34, laneWidth, _TrackHeader(icon: Icons.mic, color: KadrColors.voiceStroke, label: l.voiceoverTrack),
                          _AudioLane(controller: c, kind: AudioKind.voiceover, moving: moving, offset: offset, pps: pps,
                              addLabel: l.addVoiceover, onAdd: () => widget.onAddAudio(AudioKind.voiceover))),
                      const SizedBox(height: 6),
                      _row(34, laneWidth, _TrackHeader(icon: Icons.music_note, color: KadrColors.musicStroke, label: l.musicTrack),
                          _AudioLane(controller: c, kind: AudioKind.music, moving: moving, offset: offset, pps: pps,
                              addLabel: l.addMusic, onAdd: () => widget.onAddAudio(AudioKind.music))),
                      const SizedBox(height: 6),
                      _row(30, laneWidth, _TrackHeader(icon: Icons.text_fields, color: KadrColors.textTrack, label: l.textTrack),
                          _ItemLane(
                            controller: c,
                            items: c.project.texts,
                            moving: moving,
                            offset: offset,
                            pps: pps,
                            fill: KadrColors.textTrack,
                            ink: KadrColors.onTextTrack,
                            fontSize: 12,
                            emptyLabel: l.addText,
                            onEmptyTap: widget.onAddText,
                            onEdit: widget.onEditText,
                          )),
                      const SizedBox(height: 6),
                      _row(30, laneWidth, _TrackHeader(icon: Icons.closed_caption_outlined, color: KadrColors.caption, label: l.captionsTrack),
                          _ItemLane(
                            controller: c,
                            items: c.project.captions,
                            moving: moving,
                            offset: offset,
                            pps: pps,
                            fill: KadrColors.caption,
                            ink: KadrColors.onCaption,
                            fontSize: 11,
                            emptyLabel: l.autoCaptions,
                            onEmptyTap: widget.onAddCaptions,
                            onEdit: widget.onEditText,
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
                        color: KadrColors.text,
                        borderRadius: BorderRadius.circular(1),
                        boxShadow: [BoxShadow(color: KadrColors.bg, blurRadius: 2)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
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

/// Puts a wrapper around the part of a lane that scrolls.
typedef _MovingBuilder = Widget Function(Widget child);

/// Content of a lane, [width] wide, shifted by the playhead without being built or drawn again.
class _Moving extends StatelessWidget {
  const _Moving({required this.clock, required this.pps, required this.width, required this.child});

  final ValueListenable<double> clock;
  final double pps;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return OverflowBox(
      alignment: Alignment.centerLeft,
      minWidth: width,
      maxWidth: width,
      child: ValueListenableBuilder<double>(
        valueListenable: clock,
        builder: (context, time, child) => Transform.translate(offset: Offset(-time * pps, 0), child: child),
        child: RepaintBoundary(child: child),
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
  const _CoverHeader({required this.clip});

  final VideoClip? clip;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: KadrColors.surface),
          if (clip != null)
            Opacity(opacity: 0.45, child: _Frame(fileName: clip!.fileName, seconds: clip!.sourceStart + 0.2)),
          Icon(Icons.movie_outlined, size: 18, color: KadrColors.text),
        ],
      ),
    );
  }
}

// MARK: - Ruler

class _Ruler extends StatelessWidget {
  const _Ruler({required this.clock, required this.offset, required this.pps, required this.duration});

  final ValueListenable<double> clock;
  final double offset;
  final double pps;
  final double duration;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(child: CustomPaint(painter: _RulerPainter(clock, offset, pps, duration), size: Size.infinite));
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.clock, this.zero, this.pps, this.duration) : super(repaint: clock);

  final ValueListenable<double> clock;

  final Color color = KadrColors.textMuted;
  final double zero;
  final double pps;
  final double duration;

  @override
  void paint(Canvas canvas, Size size) {
    final offset = zero - clock.value * pps;
    final step = pps >= 90 ? 1.0 : (pps >= 40 ? 2.0 : 5.0);
    final firstVisible = math.max(0.0, -offset / pps);
    var t = (firstVisible / step).floorToDouble() * step;
    final dot = Paint()..color = color;
    while (t <= duration + step) {
      final x = offset + t * pps;
      if (x > size.width + 30) break;
      final tp = TextPainter(
        text: TextSpan(
          text: timecode(t),
          style: TextStyle(fontSize: 10, color: color, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, (size.height - tp.height) / 2));
      canvas.drawCircle(Offset(x + step / 2 * pps, size.height / 2), 1.5, dot);
      t += step;
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.zero != zero || old.pps != pps || old.duration != duration || old.color != color;
}

// MARK: - Video lane

class _VideoLane extends StatefulWidget {
  const _VideoLane({
    required this.controller,
    required this.moving,
    required this.laneWidth,
    required this.pps,
    required this.onAdd,
    required this.addLabel,
  });

  final EditorController controller;
  final _MovingBuilder moving;
  final double laneWidth;
  final double pps;
  final VoidCallback onAdd;
  final String addLabel;

  @override
  State<_VideoLane> createState() => _VideoLaneState();
}

class _VideoLaneState extends State<_VideoLane> {
  EditorController get c => widget.controller;

  // While an edge is dragged: where that edge is in the source file, before limits,
  // and how much shorter the clip got, so its other end stays still under the finger.
  double _edge = 0;
  double _lengthBefore = 0;
  String? _trimmingStart;

  // While a clip is held and moved.
  String? _movingId;
  double _movedBy = 0;
  int _target = 0;

  void _beginTrim(VideoClip clip, {required bool start}) {
    c.beginLive();
    _edge = start ? clip.sourceStart : clip.sourceEnd;
    _lengthBefore = clip.duration;
    _trimmingStart = start ? clip.id : null;
  }

  void _trim(VideoClip clip, double dx, {required bool start}) {
    _edge += dx / widget.pps * clip.speed;
    c.live(() => start ? clip.trimStart(_edge) : clip.trimEnd(_edge));
    c.peek(clip, start ? clip.sourceStart : clip.sourceEnd - 0.05);
  }

  void _endTrim(VideoClip clip, {required bool start}) {
    _trimmingStart = null;
    final i = c.project.clips.indexOf(clip);
    if (i < 0) return;
    final begin = c.project.clipStarts[i];
    c.endLive(time: start ? begin : begin + clip.duration - 0.05);
  }

  void _beginMove(VideoClip clip) {
    HapticFeedback.mediumImpact();
    c.pause();
    setState(() {
      _movingId = clip.id;
      _movedBy = 0;
      _target = c.project.clips.indexOf(clip);
    });
  }

  void _move(LongPressMoveUpdateDetails d) {
    final box = context.findRenderObject()! as RenderBox;
    final time = (box.globalToLocal(d.globalPosition).dx - widget.laneWidth / 2) / widget.pps + c.currentTime;
    final clips = c.project.clips;
    final starts = c.project.clipStarts;
    var target = 0;
    for (var i = 0; i < clips.length; i++) {
      if (clips[i].id != _movingId && starts[i] + clips[i].duration / 2 < time) target++;
    }
    setState(() {
      _movedBy = d.offsetFromOrigin.dx;
      _target = target;
    });
  }

  void _endMove() {
    final id = _movingId;
    if (id == null) return;
    setState(() => _movingId = null);
    c.moveClip(id, _target);
  }

  /// Time where the held clip would be put.
  double _dropTime(List<VideoClip> clips) {
    var time = 0.0;
    var left = _target;
    for (final clip in clips) {
      if (clip.id != _movingId && left-- == 0) return time;
      time += clip.duration;
    }
    return time;
  }

  @override
  Widget build(BuildContext context) {
    final clips = c.project.clips;
    final starts = c.project.clipStarts;
    final offset = widget.laneWidth / 2;
    final pps = widget.pps;
    var shift = 0.0;

    final strips = <Widget>[];
    for (var i = 0; i < clips.length; i++) {
      final clip = clips[i];
      if (clip.id == _trimmingStart) shift = _lengthBefore - clip.duration;
      final moving = clip.id == _movingId;
      final width = math.max(4.0, clip.duration * pps - 2);
      final left = offset + (starts[i] + shift) * pps + (moving ? _movedBy : 0);
      strips.add(Positioned(
        key: ValueKey(clip.id),
        left: left,
        top: 0,
        bottom: 0,
        width: width,
        child: GestureDetector(
          onTap: () => c.select(clip.id),
          onLongPressStart: (_) => _beginMove(clip),
          onLongPressMoveUpdate: _move,
          onLongPressEnd: (_) => _endMove(),
          onLongPressCancel: () {
            if (_movingId != null) setState(() => _movingId = null);
          },
          child: Opacity(
            opacity: moving ? 0.7 : 1,
            child: _ClipStrip(
              clip: clip,
              clock: c.clock,
              pps: pps,
              left: left,
              laneWidth: widget.laneWidth,
              width: width,
              selected: c.selectedId == clip.id,
              onTrimBegin: (start) => _beginTrim(clip, start: start),
              onTrim: (start, dx) => _trim(clip, dx, start: start),
              onTrimEnd: (start) => _endTrim(clip, start: start),
            ),
          ),
        ),
      ));
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.moving(Stack(clipBehavior: Clip.none, children: [
        ...strips,
        for (var i = 1; i < clips.length; i++)
          if (clips[i].transition != ClipTransition.none && _movingId == null && _trimmingStart == null)
            Positioned(
              left: offset + starts[i] * pps - 9,
              top: 19,
              child: IgnorePointer(
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(color: KadrColors.accent, borderRadius: BorderRadius.circular(5)),
                  child: Icon(Icons.compare_arrows, size: 13, color: KadrColors.onAccent),
                ),
              ),
            ),
        if (_movingId != null)
          Positioned(
            left: offset + _dropTime(clips) * pps - 2,
            top: 0,
            bottom: 0,
            child: Container(width: 4, color: KadrColors.accent),
          ),
        ])),
        Positioned(
          right: 10,
          top: 8,
          child: Tooltip(
            message: widget.addLabel,
            child: Material(
              color: KadrColors.text,
              borderRadius: BorderRadius.circular(10),
              elevation: 6,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: widget.onAdd,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.add, color: KadrColors.bg, size: 24),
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
  const _ClipStrip({
    required this.clip,
    required this.clock,
    required this.pps,
    required this.left,
    required this.laneWidth,
    required this.width,
    required this.selected,
    required this.onTrimBegin,
    required this.onTrim,
    required this.onTrimEnd,
  });

  final void Function(bool start) onTrimBegin;
  final void Function(bool start, double dx) onTrim;
  final void Function(bool start) onTrimEnd;

  final VideoClip clip;
  final ValueListenable<double> clock;
  final double pps;

  /// Where it is in the lane when the playhead is at 0.
  final double left;
  final double laneWidth;
  final double width;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: _Frames(clip: clip, clock: clock, pps: pps, left: left, laneWidth: laneWidth, width: width),
        ),
        if (selected) ...[
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: KadrColors.text, width: 2),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
          for (final start in [true, false])
            _TrimHandle(
              left: start,
              width: width,
              onBegin: () => onTrimBegin(start),
              onMove: (dx) => onTrim(start, dx),
              onEnd: () => onTrimEnd(start),
            ),
          Positioned(
            left: 14,
            top: 4,
            child: IgnorePointer(child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(4)),
              child: Text(
                '${clip.duration.toStringAsFixed(1)}s${clip.speed == 1 ? '' : '  ${clip.speed}x'}',
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
            )),
          ),
        ],
      ],
    );
  }
}

/// A handle at one end of a selected item. The touch area is wider than what is drawn.
class _TrimHandle extends StatelessWidget {
  const _TrimHandle({
    required this.left,
    required this.width,
    required this.onBegin,
    required this.onMove,
    required this.onEnd,
  });

  final bool left;

  /// Width of the whole item, so the two handles never cover each other.
  final double width;
  final VoidCallback onBegin;
  final void Function(double dx) onMove;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left ? 0 : null,
      right: left ? null : 0,
      top: 0,
      bottom: 0,
      width: math.min(26, width / 2),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (_) => onBegin(),
        onHorizontalDragUpdate: (d) => onMove(d.delta.dx),
        onHorizontalDragEnd: (_) => onEnd(),
        onHorizontalDragCancel: () {},
        child: Align(
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          child: _Handle(left: left),
        ),
      ),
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
      height: double.infinity,
      decoration: BoxDecoration(
        color: KadrColors.text,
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

/// The small pictures of a clip, only as many as are near the screen.
class _Frames extends StatefulWidget {
  const _Frames({
    required this.clip,
    required this.clock,
    required this.pps,
    required this.left,
    required this.laneWidth,
    required this.width,
  });

  final VideoClip clip;
  final ValueListenable<double> clock;
  final double pps;
  final double left;
  final double laneWidth;
  final double width;

  @override
  State<_Frames> createState() => _FramesState();
}

class _FramesState extends State<_Frames> {
  static const _frameWidth = 32.0;
  static const _step = 4;

  late (int, int) _shown = _near();

  /// First and last picture, in steps, with half a screen more on both sides.
  (int, int) _near() {
    final w = widget;
    final screen = w.clock.value * w.pps - w.left;
    final count = (w.width / _frameWidth).ceil();
    int picture(double x) => (x / _frameWidth / _step).floor() * _step;
    final first = picture(screen - w.laneWidth / 2).clamp(0, count);
    final last = (picture(screen + w.laneWidth * 1.5) + _step).clamp(first, count);
    return (first, last);
  }

  void _moved() {
    if (_near() != _shown) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.clock.addListener(_moved);
  }

  @override
  void didUpdateWidget(_Frames old) {
    super.didUpdateWidget(old);
    if (old.clock == widget.clock) return;
    old.clock.removeListener(_moved);
    widget.clock.addListener(_moved);
  }

  @override
  void dispose() {
    widget.clock.removeListener(_moved);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _shown = _near();
    final clip = widget.clip;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: KadrColors.surface),
        for (var i = _shown.$1; i < _shown.$2; i++)
          Positioned(
            key: ValueKey(i),
            left: i * _frameWidth,
            width: _frameWidth,
            top: 0,
            bottom: 0,
            child: _Frame(
              fileName: clip.fileName,
              seconds: clip.sourceAt(math.min((i + 0.5) * _frameWidth / widget.pps, clip.duration)),
            ),
          ),
      ],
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
        if (file == null) return ColoredBox(color: KadrColors.surface);
        return Image.file(file, fit: BoxFit.cover, gaplessPlayback: true, cacheHeight: 160);
      },
    );
  }
}

// MARK: - Audio lanes

class _AudioLane extends StatelessWidget {
  const _AudioLane({
    required this.controller,
    required this.kind,
    required this.moving,
    required this.offset,
    required this.pps,
    required this.addLabel,
    required this.onAdd,
  });

  final EditorController controller;
  final AudioKind kind;
  final _MovingBuilder moving;
  final double offset;
  final double pps;
  final String addLabel;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final items = controller.project.audio.where((a) => a.kind == kind).toList();
    final music = kind == AudioKind.music;
    final fill = music ? KadrColors.musicFill : KadrColors.voiceFill;
    final stroke = music ? KadrColors.musicStroke : KadrColors.voiceStroke;
    final label = music ? KadrColors.musicLabel : KadrColors.voiceLabel;

    return Stack(
      children: [
        const _LaneBackground(),
        if (items.isNotEmpty) moving(Stack(children: [
        for (final item in items)
          _DragBlock(
            key: ValueKey(item.id),
            controller: controller,
            id: item.id,
            offset: offset,
            pps: pps,
            start: () => item.start,
            duration: () => item.duration,
            onMove: (d) => item.start = math.max(0, item.start + d),
            onTrimStart: item.trimStart,
            onTrimEnd: item.trimEnd,
            child: _AudioBlock(item: item, fill: fill, stroke: stroke, labelColor: label),
          ),
        ])),
        if (items.isEmpty) _AddChip(label: addLabel, color: stroke, onTap: onAdd),
      ],
    );
  }
}

class _LaneBackground extends StatelessWidget {
  const _LaneBackground();

  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(color: KadrColors.lane, borderRadius: BorderRadius.circular(6)),
        ),
      );
}

/// A sound or text on its track. Tap to select; then drag it, or drag its ends.
class _DragBlock extends StatefulWidget {
  const _DragBlock({
    super.key,
    required this.controller,
    required this.id,
    required this.offset,
    required this.pps,
    required this.start,
    required this.duration,
    required this.onMove,
    required this.onTrimStart,
    required this.onTrimEnd,
    required this.child,
    this.onTapSelected,
  });

  final EditorController controller;
  final String id;
  final double offset;
  final double pps;
  final double Function() start;
  final double Function() duration;

  /// These change the item by some seconds, as far as it can go.
  final void Function(double seconds) onMove;
  final void Function(double seconds) onTrimStart;
  final void Function(double seconds) onTrimEnd;
  final VoidCallback? onTapSelected;
  final Widget child;

  @override
  State<_DragBlock> createState() => _DragBlockState();
}

class _DragBlockState extends State<_DragBlock> {
  // The part of the drag past a limit, so the item waits until the finger is back.
  double _over = 0;

  void _begin() {
    _over = 0;
    widget.controller.beginLive();
  }

  void _drag(double dx, void Function(double) change, double Function() edge) {
    final wanted = _over + dx / widget.pps;
    final before = edge();
    widget.controller.live(() => change(wanted));
    _over = wanted - (edge() - before);
  }

  void _end() => widget.controller.endLive();

  @override
  Widget build(BuildContext context) {
    final selected = widget.controller.selectedId == widget.id;
    final width = math.max(4.0, widget.duration() * widget.pps - 2);
    double end() => widget.start() + widget.duration();

    return Positioned(
      left: widget.offset + widget.start() * widget.pps,
      top: 0,
      bottom: 0,
      width: width,
      child: GestureDetector(
        dragStartBehavior: DragStartBehavior.down,
        onTap: () {
          if (selected && widget.onTapSelected != null) {
            widget.onTapSelected!();
          } else {
            widget.controller.select(widget.id);
          }
        },
        onHorizontalDragStart: selected ? (_) => _begin() : null,
        onHorizontalDragUpdate: selected ? (d) => _drag(d.delta.dx, widget.onMove, widget.start) : null,
        onHorizontalDragEnd: selected ? (_) => _end() : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (selected) ...[
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: KadrColors.text, width: 2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              _TrimHandle(
                left: true,
                width: width,
                onBegin: _begin,
                onMove: (dx) => _drag(dx, widget.onTrimStart, widget.start),
                onEnd: _end,
              ),
              _TrimHandle(
                left: false,
                width: width,
                onBegin: _begin,
                onMove: (dx) => _drag(dx, widget.onTrimEnd, end),
                onEnd: _end,
              ),
            ],
          ],
        ),
      ),
    );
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
                decoration: BoxDecoration(color: fill.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(4)),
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
    required this.controller,
    required this.items,
    required this.moving,
    required this.offset,
    required this.pps,
    required this.fill,
    required this.ink,
    required this.fontSize,
    required this.emptyLabel,
    required this.onEmptyTap,
    required this.onEdit,
  });

  final EditorController controller;
  final List<TextItem> items;
  final _MovingBuilder moving;
  final double offset;
  final double pps;
  final Color fill;
  final Color ink;
  final double fontSize;
  final String emptyLabel;
  final VoidCallback onEmptyTap;
  final void Function(TextItem) onEdit;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const _LaneBackground(),
        if (items.isNotEmpty) moving(Stack(children: [
        for (final item in items)
          _DragBlock(
            key: ValueKey(item.id),
            controller: controller,
            id: item.id,
            offset: offset,
            pps: pps,
            start: () => item.start,
            duration: () => item.duration,
            onMove: (d) => item.start = math.max(0, item.start + d),
            onTrimStart: item.trimStart,
            onTrimEnd: item.trimEnd,
            onTapSelected: () => onEdit(item),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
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
        ])),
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
