import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/services/captioner.dart';

void main() {
  test('long phrases are cut into short captions that fill the same time', () {
    final items = Captioner.toCaptions(
      voice: [(text: List.filled(20, 'كلمة').join(' '), start: 1, end: 7)],
      clips: const [],
      duration: 10,
    );
    expect(items.length, greaterThan(1));
    expect(items.every((t) => t.text.length <= 55), isTrue);
    expect(items.map((t) => t.text).join(' '), List.filled(20, 'كلمة').join(' '));
    expect(items.first.start, 1);
    expect(items.last.start + items.last.duration, closeTo(7, 1e-9));
  });

  test('the voiceover wins, and captions never overlap or pass the end', () {
    final items = Captioner.toCaptions(
      voice: [(text: 'v', start: 2, end: 4)],
      clips: [(text: 'a', start: 0, end: 2.5), (text: 'b', start: 5, end: 7), (text: 'c', start: 6, end: 20)],
      duration: 8,
    );
    expect([for (final t in items) (t.text, t.start, t.start + t.duration)], [('v', 2, 4), ('b', 5, 6), ('c', 6, 8)]);
  });

  test('silence and invented credits are not speech', () {
    final levels = [0.0, 0.0, 0.2, 0.2];
    expect(Captioner.isSpeech('مرحبا', levels, 0.2, 0.4), isTrue);
    expect(Captioner.isSpeech('مرحبا', levels, 0, 0.2), isFalse);
    expect(Captioner.isSpeech('[موسيقى]', levels, 0.2, 0.4), isFalse);
    expect(Captioner.isSpeech('ترجمة نانسي قنقر', levels, 0.2, 0.4), isFalse);
  });

  test('loudness of a WAV file', () {
    final bytes = BytesBuilder()..add('RIFF----WAVE'.codeUnits)..add('LIST'.codeUnits)..add([2, 0, 0, 0, 1, 1]);
    final samples = Int16List(3200)..fillRange(1600, 3200, 16384);
    bytes..add('data'.codeUnits)..add((ByteData(4)..setUint32(0, 6400, Endian.little)).buffer.asUint8List())..add(samples.buffer.asUint8List());
    expect(Captioner.loudness(bytes.toBytes()), [0, closeTo(0.5, 1e-6)]);
  });
}
