// Opens the real app with a sample project and stops on each screen that goes in
// the store pictures. Run by .github/workflows/ios-screens.yml.
//
// For each screen it writes MEDIA_DIR/<name>.want and waits for MEDIA_DIR/<name>.done,
// so the workflow can take a real simulator screenshot (with the status bar) in between.
// MEDIA_DIR needs scene1.mp4, scene2.mp4, scene3.mp4, voice.m4a and music.m4a.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kadr/editor/timeline.dart';
import 'package:kadr/main.dart';
import 'package:kadr/models/project.dart';
import 'package:kadr/services/media_library.dart';
import 'package:kadr/services/project_store.dart';
import 'package:kadr/services/theme_setting.dart';
import 'package:material_ui/material_ui.dart';

const _media = String.fromEnvironment('MEDIA_DIR');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Draw like the normal app, so videos and thumbnails appear without pumping.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<void> settle(WidgetTester tester, [int seconds = 2]) => tester.pump(Duration(seconds: seconds));

  Future<void> shoot(WidgetTester tester, String name) async {
    final done = File('$_media/$name.done');
    if (done.existsSync()) done.deleteSync();
    File('$_media/$name.want').writeAsStringSync('');
    // The simulator on the build machine can need minutes for one picture.
    for (var i = 0; i < 600 && !done.existsSync(); i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(done.existsSync(), isTrue, reason: 'No screenshot was taken for $name');
  }

  for (final lang in ['en', 'ar']) {
    testWidgets('store screens $lang', (tester) async {
      final ar = lang == 'ar';
      binding.platformDispatcher.localesTestValue = [Locale(lang)];
      addTearDown(binding.platformDispatcher.clearLocalesTestValue);

      // On Android the media can only be put in place once the app is installed.
      for (var i = 0; i < 120 && !File('$_media/voice.m4a').existsSync(); i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      await MediaLibrary.init();
      VideoClip clip(int scene, double start, double end) =>
          VideoClip(fileName: 'scene$scene.mp4', sourceStart: start, sourceEnd: end);
      String name(int i) => ar ? 'مشروع $i' : 'Project $i';

      // Deleting old projects also deletes their media, so the media is copied after.
      final store = ProjectStore();
      await store.load();
      for (final p in [...store.projects]) {
        await store.delete(p);
      }
      for (final f in ['scene1.mp4', 'scene2.mp4', 'scene3.mp4', 'voice.m4a', 'music.m4a']) {
        await File('$_media/$f').copy(MediaLibrary.pathFor(f));
      }
      // The store sorts by save time, so the main project is saved last.
      await store.save(Project(name: name(1), clips: [clip(3, 0, 5)]));
      await store.save(Project(name: name(2), clips: [clip(2, 0, 5), clip(1, 0, 5)]));
      final main = Project(
        name: name(3),
        clips: [clip(1, 0, 1.6), clip(1, 1.6, 4), clip(1, 4, 6), clip(2, 0, 5), clip(3, 0, 5)],
        audio: [
          AudioItem(kind: AudioKind.voiceover, fileName: 'voice.m4a', name: ar ? 'تعليقي' : 'My voice', start: 2.9, duration: 5),
          AudioItem(kind: AudioKind.music, fileName: 'music.m4a', name: ar ? 'لحن الصيف' : 'Summer beat', start: 2.25, duration: 10),
        ],
        texts: [TextItem(text: ar ? 'وقت الغروب' : 'Golden hour', start: 3.3, duration: 3)],
      );
      await store.save(main);

      await tester.pumpWidget(KadrApp(key: UniqueKey(), store: store, theme: ThemeSetting()));
      await settle(tester, 4);
      await shoot(tester, '$lang-home');

      await tester.tap(find.text(name(3)));
      await settle(tester, 5);
      final c = tester.widget<Timeline>(find.byType(Timeline)).controller;
      // The editor goes back to the start when the videos finish loading.
      for (var i = 0; i < 120 && c.textureId == null; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      await settle(tester, 1);
      await c.seek(4.78);
      await settle(tester, 3);
      await shoot(tester, '$lang-editor');

      c.selectClipUnderPlayhead();
      await settle(tester);
      await shoot(tester, '$lang-split');

      c.clearSelection();
      await settle(tester, 1);
      // The words are on the timeline item; the preview paints its own copy.
      await tester.tap(find.text(ar ? 'وقت الغروب' : 'Golden hour').last);
      await settle(tester, 3);
      final words = tester.widget<TextField>(find.byType(TextField)).controller!;
      words.selection = TextSelection.collapsed(offset: words.text.length);
      await settle(tester, 1);
      await shoot(tester, '$lang-text');

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(tester);
      await tester.tap(find.text(ar ? 'تصدير' : 'Export'));
      // Stop while a real export is running, once it shows some progress.
      final progress = find.byWidgetPredicate((w) => w is LinearProgressIndicator && (w.value ?? 0) > 0.35);
      for (var i = 0; i < 600 && progress.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await shoot(tester, '$lang-export');
      final cancel = find.text(ar ? 'إلغاء' : 'Cancel');
      if (cancel.evaluate().isNotEmpty) await tester.tap(cancel);
      // The app must still be open when the export ends and closes its dialog.
      final dialog = find.byType(LinearProgressIndicator);
      for (var i = 0; i < 240 && dialog.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      await settle(tester);
    }, timeout: const Timeout(Duration(minutes: 18)));
  }
}
