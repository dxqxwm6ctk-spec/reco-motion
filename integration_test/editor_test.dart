// Uses the editor like a person does: cuts, drags and saves, on a device.
// Needs the same MEDIA_DIR as export_test.dart. With SHOTS=true it waits a moment at each
// screen, so a screenshot can be taken from outside.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kadr/editor/editor_screen.dart';
import 'package:kadr/editor/editor_toolbar.dart';
import 'package:kadr/editor/preview.dart';
import 'package:kadr/editor/timeline.dart';
import 'package:kadr/l10n/app_localizations.dart';
import 'package:kadr/main.dart' show kadrLocalizationsDelegates;
import 'package:kadr/models/looks.dart';
import 'package:kadr/models/project.dart';
import 'package:kadr/services/media_library.dart';
import 'package:kadr/services/project_store.dart';
import 'package:kadr/theme.dart';
import 'package:material_ui/material_ui.dart';

const _media = String.fromEnvironment('MEDIA_DIR');
const _shots = bool.fromEnvironment('SHOTS');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('edits are applied and saved', (tester) async {
    await MediaLibrary.init();
    for (final f in ['a.mp4', 'b.mp4', 'm.m4a']) {
      await File('$_media/$f').copy(MediaLibrary.pathFor(f));
    }
    final store = ProjectStore();
    await store.load();
    final project = Project(
      name: 'Editor test',
      clips: [
        VideoClip(fileName: 'a.mp4', sourceStart: 0, sourceEnd: 3),
        VideoClip(fileName: 'b.mp4', sourceStart: 0, sourceEnd: 3),
      ],
      audio: [AudioItem(kind: AudioKind.music, fileName: 'm.m4a', name: 'Song', start: 0, duration: 2, sourceLength: 10)],
      texts: [TextItem(text: 'مرحباً بالعالم', start: 0, duration: 2)],
      captions: [TextItem(text: 'هذه ترجمة', start: 0, duration: 2, boxed: true)],
    );
    await store.save(project);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildKadrTheme(),
      locale: const Locale('ar'),
      localizationsDelegates: kadrLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: EditorScreen(project: project, store: store),
    ));

    Future<void> settle([int ms = 700]) => tester.pump(Duration(milliseconds: ms));
    Future<void> shot(String name) async {
      debugPrint('SHOT $name');
      if (_shots) await settle(4000);
    }

    for (var i = 0; i < 60 && find.byType(Preview).evaluate().isEmpty; i++) {
      await settle(250);
    }
    await settle();
    Project saved() => store.projects.firstWhere((p) => p.id == project.id);
    final l = AppLocalizations.of(tester.element(find.byType(EditorScreen)));

    // The timeline starts in the middle of its lane, 64 pixels a second.
    final lanes = tester.getRect(find.byType(Timeline));
    final zero = lanes.left + 60 + (lanes.width - 60) / 2;
    const clipY = 54.0, musicY = 146.0;
    Offset at(double seconds, double y) => Offset(zero + seconds * 64, lanes.top + y);

    Future<void> drag(Offset from, double dx, {bool hold = false, double dy = 0}) async {
      final finger = await tester.startGesture(from);
      if (hold) await settle(800);
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(Offset(dx / 10, dy / 10));
        await settle(30);
      }
      // At rest, or the timeline slides on.
      await settle(150);
      await finger.up();
      await settle();
    }

    Future<void> tool(String label) async {
      await tester.scrollUntilVisible(
        find.text(label),
        60,
        scrollable: find.descendant(of: find.byType(EditorToolbar), matching: find.byType(Scrollable)),
      );
      await tester.ensureVisible(find.text(label));
      await settle(200);
      await tester.tap(find.text(label));
    }

    await shot('start');

    // Cut one second off the start of the first clip.
    await tester.tapAt(at(1, clipY));
    await settle();
    await shot('clip');
    await drag(at(0, clipY) + const Offset(6, 0), 64);
    expect(saved().clips[0].sourceStart, closeTo(1, 0.15));
    await tester.tap(find.byTooltip(l.undo));
    await settle();
    expect(saved().clips[0].sourceStart, 0);

    // Hold the first clip and drag it behind the second, with the cut in the middle.
    await drag(at(0, 8), -3 * 64);
    await drag(at(-1, clipY), 2.7 * 64, hold: true);
    expect([for (final c in saved().clips) c.fileName], ['b.mp4', 'a.mp4']);
    await tester.tap(find.byTooltip(l.undo));
    await settle();
    // Back to the start of the video.
    await drag(at(0, 8), 400);

    // Move the music half a second later.
    await tester.tapAt(at(1, musicY));
    await settle();
    await drag(at(1, musicY), 32);
    expect(saved().audio.single.start, closeTo(0.5, 0.1));
    expect(saved().audio.single.duration, 2);
    await shot('music');

    // Drag the text to the middle of the picture.
    final frame = tester.getRect(find.byType(Preview));
    await drag(Offset(frame.center.dx, frame.top + frame.width * 0.13), 0, dy: frame.height * 0.3);
    expect(saved().texts.single.y, greaterThan(0.3));
    await shot('text');
    // It can be undone and done again.
    await tester.tap(find.byTooltip(l.undo));
    await settle();
    expect(saved().texts.single.y, isNull);
    await tester.tap(find.byTooltip(l.redo));
    await settle();
    expect(saved().texts.single.y, isNotNull);

    // A filter and the frame shape.
    await tester.tapAt(at(1, clipY));
    await settle();
    await tool(l.filter);
    await settle();
    await tester.tap(find.text(l.lookMono));
    await settle();
    await shot('filter');
    expect(saved().clips[0].look, Look.mono);
    await tester.tapAt(const Offset(20, 120));
    await settle();
    await tester.tap(find.byTooltip(l.backToTools));
    await settle();
    await tool(l.format);
    await settle();
    await tester.tap(find.text('1:1'));
    await settle();
    await shot('format');
    expect(saved().shape, FrameShape.square);
    await tester.tapAt(const Offset(20, 120));
    await settle();

    // Text options with the keyboard open. A layout that does not fit fails the test.
    await tool(l.text);
    await settle(1500);
    await shot('sheet');
    await tester.tap(find.byTooltip(l.done));
    await settle();
    expect(saved().texts, hasLength(2));
    await tester.tap(find.byTooltip(l.undo));
    await settle();

    // Record the voice. The microphone permission was given from outside.
    await tool(l.voiceover);
    await settle();
    await tester.tap(find.text(l.recordVoice));
    await settle();
    await tester.tap(find.text(l.startRecording));
    await settle(3000);
    await shot('record');
    await tester.tap(find.text(l.stopRecording));
    await settle(2500);
    final voice = saved().audio.where((a) => a.kind == AudioKind.voiceover).single;
    expect(voice.duration, greaterThan(1.5));
    expect(voice.start, 0);

    // What is on the disk is the same as in the app.
    final again = ProjectStore();
    await again.load();
    expect(again.projects.firstWhere((p) => p.id == project.id).toJson(), saved().toJson());

    // Captions sheet and playing.
    await tool(l.captions);
    await settle();
    await shot('captions');
    await tester.tapAt(const Offset(20, 120));
    await settle();
    await tester.tap(find.byTooltip(l.play));
    await settle(1500);
    expect(find.byTooltip(l.pause), findsOneWidget);
    await store.delete(saved());
  });
}
