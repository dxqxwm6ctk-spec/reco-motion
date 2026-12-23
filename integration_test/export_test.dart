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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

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
      await Exporter().run(await project(), aspect: 9 / 16, resolution: '720p', onProgress: (_) {});
    });
  });

  testWidgets('cancel stops the export', (tester) async {
    await tester.runAsync(() async {
      final exporter = Exporter();
      final run = exporter.run(await project(), aspect: 9 / 16, resolution: '720p', onProgress: (_) {});
      await exporter.cancel();
      await expectLater(run, throwsA(isA<ExportCancelled>()));
    });
  });
}
