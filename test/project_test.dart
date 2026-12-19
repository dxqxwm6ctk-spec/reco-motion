import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/models/project.dart';

void main() {
  Project sample() => Project(
        name: 'Test',
        clips: [
          VideoClip(fileName: 'a.mp4', sourceStart: 0, sourceEnd: 4),
          VideoClip(fileName: 'b.mp4', sourceStart: 1, sourceEnd: 3),
        ],
        audio: [AudioItem(kind: AudioKind.music, fileName: 'm.m4a', name: 'Song', start: 1, duration: 10)],
        texts: [TextItem(text: 'مرحباً', start: 0.5, duration: 2)],
      );

  test('duration and clip starts', () {
    final p = sample();
    expect(p.duration, 6);
    expect(p.clipStarts, [0, 4]);
  });

  test('clip under the playhead', () {
    final p = sample();
    expect(p.clipIndexAt(0), 0);
    expect(p.clipIndexAt(3.9), 0);
    expect(p.clipIndexAt(4.0), 1);
    expect(p.clipIndexAt(6.0), 1);
  });

  test('JSON round trip keeps everything', () {
    final p = sample();
    final copy = p.copy();
    expect(copy.toJson(), p.toJson());
    expect(copy.texts.first.text, 'مرحباً');
    expect(copy.audio.first.kind, AudioKind.music);
  });

  test('text visibility', () {
    final t = TextItem(text: 'x', start: 1, duration: 2);
    expect(t.isVisibleAt(0.9), isFalse);
    expect(t.isVisibleAt(1), isTrue);
    expect(t.isVisibleAt(3), isFalse);
  });
}
