// Writes captions for real speech on a device. Downloads the small test model once.
//
// Needs speech.m4a in MEDIA_DIR. WORDS are some words that must be found, LANG its language:
//   flutter test integration_test/captions_test.dart --dart-define=MEDIA_DIR=... --dart-define=WORDS=hello,video
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kadr/models/project.dart';
import 'package:kadr/services/captioner.dart';
import 'package:kadr/services/media_library.dart';
import 'package:whisper_ggml/whisper_ggml.dart' show WhisperModel;

const _media = String.fromEnvironment('MEDIA_DIR');
const _words = String.fromEnvironment('WORDS');
const _lang = String.fromEnvironment('LANG', defaultValue: 'en');
const _model = String.fromEnvironment('MODEL', defaultValue: 'base');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('captions for speech', (tester) async {
    await tester.runAsync(() async {
      await MediaLibrary.init();
      for (final f in ['speech.m4a', 'b.mp4']) {
        await File('$_media/$f').copy(MediaLibrary.pathFor(f));
      }
      final project = Project(
        name: 'Test',
        clips: [VideoClip(fileName: 'b.mp4', sourceStart: 0, sourceEnd: 3, speed: 0.25)],
        audio: [AudioItem(kind: AudioKind.voiceover, fileName: 'speech.m4a', name: 's', start: 2, duration: 8)],
      );
      final model = WhisperModel.values.byName(_model);
      final captioner = Captioner();
      await captioner.download(model, (_) {});
      expect(await captioner.hasModel(model), isTrue);
      final watch = Stopwatch()..start();
      final items = await captioner.run(project, model, _lang, (_) {});
      final lines = [for (final t in items) '${t.start.toStringAsFixed(1)}-${(t.start + t.duration).toStringAsFixed(1)} ${t.text}'];
      final report = 'captions in ${watch.elapsed.inSeconds}s: ${lines.join(' | ')}';
      debugPrint(report);
      try {
        File('$_media/captions.txt').writeAsStringSync(report, flush: true);
      } on FileSystemException {
        // Only the workflow reads it.
      }
      expect(items, isNotEmpty);
      expect(items.first.start, greaterThanOrEqualTo(1.9));
      final text = items.map((t) => t.text).join(' ').toLowerCase();
      for (final word in _words.split(',')) {
        expect(text, contains(word));
      }
    });
  }, timeout: const Timeout(Duration(minutes: 10)));
}
