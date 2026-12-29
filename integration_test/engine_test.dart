// Plays a project with layers in the editor's preview, seeks in it and exports it.
//
// Needs scene1.mp4, scene2.mp4, scene3.mp4 and music.m4a from store/design/media in MEDIA_DIR.
// At each "SHOT name" line it waits, so a screenshot can be taken from outside.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kadr/editor/timeline.dart';
import 'package:kadr/main.dart';
import 'package:kadr/models/looks.dart';
import 'package:kadr/models/project.dart';
import 'package:kadr/services/exporter.dart';
import 'package:kadr/services/media_library.dart';
import 'package:kadr/services/project_store.dart';
import 'package:kadr/services/theme_setting.dart';
import 'package:material_ui/material_ui.dart';

const _media = String.fromEnvironment('MEDIA_DIR');

void _step(String text) {
  debugPrint('ENGINE $text');
  try {
    File('$_media/engine.txt').writeAsStringSync('$text\n', mode: FileMode.append, flush: true);
  } on FileSystemException {
    // Android does not allow writing there; its lines are read from the log.
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the preview plays, seeks and matches the export', (tester) async {
    final policy = binding.framePolicy;
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
    addTearDown(() => binding.framePolicy = policy);
    binding.platformDispatcher.localesTestValue = [const Locale('ar')];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);

    Future<void> wait([int ms = 1500]) => tester.pump(Duration(milliseconds: ms));
    Future<void> shot(String name) async {
      // A slow emulator needs some seconds to show a new moment.
      await wait(4000);
      _step('SHOT $name');
      await wait(4000);
    }

    await MediaLibrary.init();
    for (final f in ['scene1.mp4', 'scene2.mp4', 'scene3.mp4', 'music.m4a']) {
      await File('$_media/$f').copy(MediaLibrary.pathFor(f));
    }
    final store = ProjectStore();
    await store.load();
    final project = Project(
      name: 'Engine',
      clips: [
        VideoClip(fileName: 'scene1.mp4', sourceStart: 0, sourceEnd: 3),
        VideoClip(fileName: 'scene2.mp4', sourceStart: 0, sourceEnd: 4, speed: 2, transition: ClipTransition.fade),
        VideoClip(fileName: 'scene1.mp4', sourceStart: 1, sourceEnd: 2, look: Look.mono),
      ],
      layers: [
        LayerItem(
          clip: VideoClip(fileName: 'scene3.mp4', sourceStart: 0, sourceEnd: 4, speed: 2, volume: 0),
          start: 0.5, x: 0.7, y: 0.35, scale: 0.4, rotation: 15, opacity: 0.8,
        ),
        LayerItem(clip: VideoClip(fileName: 'scene2.mp4', sourceStart: 0, sourceEnd: 1.5), start: 1.5, x: 0.3, y: 0.7, scale: 0.3, rotation: -20),
      ],
      audio: [AudioItem(kind: AudioKind.music, fileName: 'music.m4a', name: 'Song', start: 1, duration: 4, sourceLength: 10, volume: 0.5)],
      texts: [TextItem(text: 'على البحر', start: 0, duration: 2)],
    );
    await store.save(project);
    final theme = ThemeSetting();
    await tester.pumpWidget(KadrApp(key: UniqueKey(), store: store, theme: theme));
    await wait(3000);
    await shot('home');
    await tester.tap(find.text('Engine'));
    for (var i = 0; i < 60 && find.byType(Timeline).evaluate().isEmpty; i++) {
      await wait(500);
    }
    final c = tester.widget<Timeline>(find.byType(Timeline)).controller;
    for (var i = 0; i < 60 && c.textureId == null; i++) {
      await wait(500);
    }
    await wait(4000);

    for (final t in [1.0, 1.8, 3.0, 4.0, 5.5]) {
      await c.seek(t);
      await wait(1500);
      await shot('at-$t');
    }

    // From the start to the end, and the clock follows the player.
    await c.seek(0);
    final watch = Stopwatch()..start();
    await c.play();
    var last = -1.0;
    while (c.isPlaying && watch.elapsed.inSeconds < 60) {
      await wait(500);
      expect(c.currentTime, greaterThanOrEqualTo(last), reason: 'The playhead went back');
      last = c.currentTime;
      debugPrint('ENGINE at ${watch.elapsedMilliseconds} ms: ${last.toStringAsFixed(2)}');
    }
    expect(c.isPlaying, isFalse, reason: 'It never reached the end: $last');
    expect(c.currentTime, closeTo(project.duration, 0.05));
    _step('played ${project.duration} s in ${watch.elapsedMilliseconds} ms');

    // Many quick seeks, like a finger on the timeline: the last one counts.
    for (var i = 0; i < 60; i++) {
      await c.seek(i / 60 * 5);
      await wait(16);
    }
    await c.seek(1.8);
    await wait(2000);
    await shot('scrubbed');

    // An edit gives the player a new video at the same moment.
    c.selectClipUnderPlayhead();
    await c.editClip(c.selectedId!, (clip) => clip.look = Look.mono);
    await wait(2000);
    expect(c.currentTime, closeTo(1.8, 0.001));
    await shot('edited');
    await c.undo();
    await wait(1500);
    await theme.choose(ThemeMode.light);
    await wait(1500);
    await shot('light');

    await c.releasePlayer();
    final file = await Exporter().run(project, aspect: 9 / 16, resolution: '720p', onProgress: (_) {});
    _step('exported');
    debugPrint('ENGINE FILE $file');
    await wait(5000);
    await c.restorePlayer();
    await wait(3000);
    await shot('after-export');
    await store.delete(project);
    await theme.choose(ThemeMode.dark);
    _step('all worked');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
