import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/editor/text_overlay.dart';
import 'package:kadr/models/looks.dart';
import 'package:kadr/models/project.dart';

void main() {
  VideoClip clip({double start = 0, double end = 4, double speed = 1, bool image = false}) =>
      VideoClip(fileName: 'a', sourceStart: start, sourceEnd: end, sourceLength: 6, speed: speed, isImage: image);

  test('projects saved by version 1.0 still open', () {
    final p = Project.fromJson({
      'id': 'p', 'name': 'Old', 'createdAt': '2026-12-01T00:00:00.000', 'updatedAt': '2026-12-01T00:00:00.000',
      'clips': [{'id': 'c', 'fileName': 'a.mp4', 'sourceStart': 1, 'sourceEnd': 3}],
      'audio': [{'id': 'a', 'kind': 'music', 'fileName': 'm.m4a', 'name': 'm', 'start': 0, 'duration': 5}],
      'texts': [{'id': 't', 'text': 'x', 'start': 0, 'duration': 1}],
      'captions': <Object>[],
    });
    expect((p.duration, p.shape, p.fill), (2, FrameShape.original, false));
    expect((p.clips.single.speed, p.clips.single.volume, p.clips.single.look), (1, 1, Look.none));
    expect((p.audio.single.sourceStart, p.audio.single.sourceLength), (0, 5));
    expect((p.texts.single.color, p.texts.single.x), (0xFFFFFFFF, null));
  });

  test('speed changes the length and the source position', () {
    final c = clip(speed: 2);
    expect(c.duration, 2);
    expect(c.sourceAt(1), 2);
  });

  test('trimming stays inside the file', () {
    final c = clip(start: 1);
    c.trimEnd(99);
    expect(c.sourceEnd, 6);
    c.trimStart(-5);
    expect(c.sourceStart, 0);
    c.trimStart(99);
    expect(c.duration, closeTo(VideoClip.minSeconds, 1e-9));
    final photo = clip(image: true)..trimEnd(99);
    expect(photo.duration, VideoClip.maxImageSeconds);
  });

  test('trimming a sound keeps the other end still', () {
    final a = AudioItem(kind: AudioKind.music, fileName: 'm', name: 'm', start: 2, duration: 5);
    a.trimStart(1);
    expect((a.start, a.sourceStart, a.duration), (3, 1, 4));
    a.trimStart(-9);
    expect((a.start, a.sourceStart, a.duration), (2, 0, 5));
    a.trimEnd(9);
    expect(a.duration, 5);
  });

  test('transitions sit on the cut and never overlap', () {
    final p = Project(name: 'p', clips: [clip(), clip(end: 0.5), clip()]);
    p.clips[0].transition = ClipTransition.fade; // No clip before it.
    p.clips[1].transition = ClipTransition.fade;
    p.clips[2].transition = ClipTransition.zoom;
    final t = p.transitions;
    expect([for (final x in t) x.cut], [4.0, 4.5]);
    expect(t[0].end, lessThanOrEqualTo(t[1].start));
    expect(t[0].amountAt(4), 1);
    expect(t[0].amountAt(3.8), closeTo(0.5, 1e-9));
    expect(t[0].amountAt(1), 0);
  });

  test('a copy of a project has its own id and the same content', () {
    final p = Project(name: 'p', clips: [clip()], fill: true, shape: FrameShape.square);
    final copy = p.duplicate('q');
    expect(copy.id, isNot(p.id));
    expect((copy.name, copy.fill, copy.shape, copy.duration), ('q', true, FrameShape.square, 4));
  });

  testWidgets('a moved text is centred where it was put', (tester) async {
    final painter = TextOverlayPainter(
      texts: [TextItem(text: 'مرحباً', start: 0, duration: 1, x: 0.25, y: 0.75, size: 2, boxed: true)],
      captions: [TextItem(text: 'c', start: 0, duration: 1)],
    );
    final rects = painter.rects(const Size(400, 800));
    expect((rects[0].$2.center - const Offset(100, 600)).distance, lessThan(0.01));
    expect(rects[1].$2.bottom, lessThan(800));
  });
}
