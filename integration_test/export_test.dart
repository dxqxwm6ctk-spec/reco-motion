// Exports a real project on a device and saves it to the gallery.
//
// Needs a.mp4 (portrait, with sound), b.mp4 (landscape, silent) and m.m4a in a
// folder the app can read:
//   flutter test integration_test --dart-define=MEDIA_DIR=/data/local/tmp/reco
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kadr/models/looks.dart';
import 'package:kadr/models/project.dart';
import 'package:kadr/services/exporter.dart';
import 'package:kadr/services/media_library.dart';
import 'package:video_player/video_player.dart';

import 'captions_test.dart' as captions;
import 'engine_test.dart' as engine;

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

  testWidgets('exports photos, speed, filters, transitions and volume together', (tester) async {
    await tester.runAsync(() async {
      final p = await project();
      // A photo: green on the left, white on the right.
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..drawRect(const ui.Rect.fromLTWH(0, 0, 300, 300), ui.Paint()..color = const ui.Color(0xFF00FF00))
        ..drawRect(const ui.Rect.fromLTWH(300, 0, 300, 300), ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      final image = await recorder.endRecording().toImage(600, 300);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final photo = File('${Directory.systemTemp.path}/photo.png');
      await photo.writeAsBytes(png!.buffer.asUint8List());
      final photos = await MediaLibrary.importClips([XFile(photo.path)]);
      expect(photos.single.isImage, isTrue);

      p.clips
        ..clear()
        ..addAll([
          photos.single..trimEnd(1),
          VideoClip(fileName: 'a.mp4', sourceStart: 0, sourceEnd: 3, speed: 1.5, volume: 0.3, look: Look.mono,
              transition: ClipTransition.fade),
          VideoClip(fileName: 'b.mp4', sourceStart: 0, sourceEnd: 1, speed: 0.5, transition: ClipTransition.flash),
          VideoClip(fileName: 'a.mp4', sourceStart: 1, sourceEnd: 2, look: Look.warm, transition: ClipTransition.zoom),
        ]);
      p.layers.addAll([
        LayerItem(clip: VideoClip(fileName: 'b.mp4', sourceStart: 0, sourceEnd: 2), start: 2, x: 0.3, y: 0.2, scale: 0.4, rotation: 30),
        LayerItem(clip: photos.single..trimEnd(1), start: 4.5, x: 0.7, y: 0.8, scale: 0.3, opacity: 0.5),
      ]);
      p.audio.single
        ..trimStart(1)
        ..volume = 0.5;
      p.texts
        ..clear()
        ..add(TextItem(text: 'ملوّن', start: 1.5, duration: 1, x: 0.5, y: 0.5, size: 2, color: 0xFFFFD60A, boxed: true));
      p
        ..shape = FrameShape.square
        ..fill = true;
      expect(p.duration, closeTo(6, 0.001));
      _step('all features start');
      final file = await Exporter().run(p, aspect: 1, resolution: '720p', onProgress: (_) {});
      final player = VideoPlayerController.file(File(file));
      await player.initialize();
      final seconds = player.value.duration.inMilliseconds / 1000;
      await player.dispose();
      _step('all features length $seconds');
      expect(seconds, closeTo(6, 0.15));
      _step('all features saved');
    });
  });

  // The iOS workflow tests these in the same app, because every build takes long.
  if (const bool.hasEnvironment('WORDS')) {
    engine.main();
    captions.main();
  }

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
