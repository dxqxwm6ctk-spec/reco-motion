import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/models/project.dart';
import 'package:kadr/services/exporter.dart';

void main() {
  Project project(List<TextItem> texts) => Project(
        name: 'Test',
        clips: [VideoClip(fileName: 'a.mp4', sourceStart: 2, sourceEnd: 8)],
        texts: texts,
      );

  test('no texts means no overlays', () {
    expect(Exporter.overlaySpans(project([])), isEmpty);
    expect(Exporter.overlaySpans(project([TextItem(text: '  ', start: 1, duration: 2)])), isEmpty);
  });

  test('overlapping texts are split into spans', () {
    final spans = Exporter.overlaySpans(project([
      TextItem(text: 'a', start: 1, duration: 3),
      TextItem(text: 'b', start: 3, duration: 2),
    ]));
    expect([for (final s in spans) (s.start, s.end, [for (final t in s.texts) t.text].join())], [(1.0, 3.0, 'a'), (3.0, 4.0, 'ab'), (4.0, 5.0, 'b')]);
  });

  test('texts past the end are cut to the video length', () {
    final spans = Exporter.overlaySpans(project([TextItem(text: 'a', start: 5, duration: 10)]));
    expect((spans.single.start, spans.single.end), (5.0, 6.0));
  });

  test('output size keeps the shape and is even', () {
    expect(Exporter.outputSize(16 / 9, '1080p'), (1920, 1080));
    expect(Exporter.outputSize(9 / 16, '720p'), (720, 1280));
    expect(Exporter.outputSize(1, '4K'), (2160, 2160));
    final (w, h) = Exporter.outputSize(0.4613, '1080p');
    expect(w.isEven && h.isEven, isTrue);
  });
}
