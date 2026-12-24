// Exports a real project on a device and saves it to the gallery.
//
// Needs a.mp4 (portrait, with sound), b.mp4 (landscape, silent) and m.m4a in a
// folder the app can read:
//   flutter test integration_test --dart-define=MEDIA_DIR=/data/local/tmp/reco
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kadr/models/project.dart';
import 'package:kadr/services/exporter.dart';
import 'package:kadr/services/media_library.dart';

const _media = String.fromEnvironment('MEDIA_DIR');

/// Adds a line to MEDIA_DIR/steps.txt, which .github/workflows/ios-check.yml waits for.
/// Other devices may not allow writing there, and do not need it.
void _step(String text) {
  try {
    File('$_media/steps.txt').writeAsStringSync('${DateTime.now().toIso8601String()} $text\n', mode: FileMode.append, flush: true);
  } on FileSystemException {
    // Not needed for the test itself.
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(() async {
    for (final f in binding.failureMethodsDetails) {
      _step('FAILED ${f.methodName}: ${f.details}');
    }
    _step(binding.failureMethodsDetails.isEmpty ? 'DONE passed' : 'DONE failed');
  });

  Future<Project> project() async {
    await MediaLibrary.init();
    for (final name in ['a.mp4', 'b.mp4', 'm.m4a']) {
      await File('$_media/$name').copy(MediaLibrary.pathFor(name));
    }
    return Project(
      name: 'Test',
      clips: [
        VideoClip(fileName: 'a.mp4', sourceStart: 1, sourceEnd: 3),
        VideoClip(fileName: 'b.mp4', sourceStart: 0, sourceEnd: 2),
      ],
      audio: [AudioItem(kind: AudioKind.music, fileName: 'm.m4a', name: 'm', start: 1, duration: 10)],
      texts: [TextItem(text: 'مرحباً بالعالم', start: 2.5, duration: 1)],
    );
  }

  testWidgets('exports clips, music and text', (tester) async {
    await tester.runAsync(() async {
      _step('export starts');
      var shown = -1;
      await Exporter().run(await project(), aspect: 9 / 16, resolution: '720p', onProgress: (v) {
        final tenth = (v * 10).floor();
        if (tenth != shown) _step('progress ${(shown = tenth) * 10}%');
      });
      _step('export saved to the gallery');
    });
  });

  testWidgets('cancel stops the export', (tester) async {
    await tester.runAsync(() async {
      final exporter = Exporter();
      final run = exporter.run(await project(), aspect: 9 / 16, resolution: '720p', onProgress: (_) {});
      await exporter.cancel();
      await expectLater(run, throwsA(isA<ExportCancelled>()));
      _step('cancel works');
    });
  });
}
