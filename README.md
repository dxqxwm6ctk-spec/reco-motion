# RECO MOTION · Flutter video editor

Your Vision. Your Motion.

Android + iOS. Dark + lavender design, Arabic (Modern Standard) and English with right-to-left layout.
Built with Flutter 3.50 (Dart 3.14). Checked with `flutter analyze` (no issues) and `flutter test` (model tests pass). Tested on an Android emulator; not yet run on a real phone.

## Run it on Windows (Android)
1. Install Flutter for Windows and Android Studio (with an Android emulator), then run `flutter doctor` until Android shows a green tick.
2. In this folder: `flutter pub get`
3. Start the emulator, or plug in an Android phone with USB debugging turned on.
4. `flutter run`

The app follows the phone's language: set the emulator or phone to Arabic to see the Arabic interface.
Windows desktop is not a target for now, because the video player plugin does not support it.

## iOS
No Mac needed for TestFlight: the GitHub Actions workflow `iOS TestFlight` builds the app on a macOS runner and uploads it. Setup steps (in Arabic): [docs/TESTFLIGHT.md](docs/TESTFLIGHT.md).

Local iOS builds need a Mac with Xcode: `flutter pub get`, then `cd ios && pod install`, then `flutter run` or open `ios/Runner.xcworkspace`.

## What works now
- Home: new project from the gallery (several videos at once), project grid with thumbnails, long press to delete. Projects are saved on the device.
- Editor: preview (tap to play or pause), time, undo and redo.
- Multi-track timeline: video (frame strips), voiceover, music, text, captions. Fixed centre playhead, one finger to scrub, two fingers to zoom, tap a clip to select it, "+" to add more videos.
- Export: 720p to 4K MP4 with clips, sound, music and text, saved to the gallery. Media3 Transformer on Android (`VideoExporter.kt`), AVFoundation on iOS (`VideoExporter.swift`).
- Tools: split at playhead, delete clip, add music or voiceover from files (played in sync), add and edit text (shown on the preview).

## Not built yet
Auto captions, auto cut, beat sync, effects, filters, speed, voice recording, real audio waveforms. These are not shown in the app.

## Export test on a device
`flutter test integration_test --dart-define=MEDIA_DIR=<folder>`: see the top of `integration_test/export_test.dart`. The `iOS check` workflow runs it on an iPhone simulator.

## Android release
Create an upload key, then `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword` (never committed), then `flutter build appbundle`.

## Packages
video_player (playback), just_audio (music and voiceover), image_picker (videos from the gallery), file_picker (audio files), fc_native_video_thumbnail (timeline frames), path_provider, uuid, intl, flutter_localizations.

## Folders
- `lib/main.dart` app start
- `lib/theme.dart` colours
- `lib/l10n` Arabic and English text (`app_ar.arb`, `app_en.arb`)
- `lib/models` project data
- `lib/services` saving projects, media files, thumbnails
- `lib/screens` home
- `lib/editor` editor screen, playback controller, timeline, toolbar
- `test` model tests
