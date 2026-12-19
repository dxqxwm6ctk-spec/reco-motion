# RECO MOTION · Flutter video editor

Your Vision. Your Motion.

Android + iOS. Dark + lavender design, Arabic (Modern Standard) and English with right-to-left layout.
Built with Flutter 3.50 (Dart 3.14). Checked with `flutter analyze` (no issues) and `flutter test` (model tests pass). Not yet run on a phone.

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
- Tools: split at playhead, delete clip, add music or voiceover from files (played in sync), add and edit text (shown on the preview).

## Not built yet (shows "Coming soon")
Export, auto captions, auto cut, beat sync, effects, filters, speed, voice recording, real audio waveforms.

## Packages
video_player (playback), just_audio (music and voiceover), image_picker (videos from the gallery), file_picker (audio files), fc_native_video_thumbnail (timeline frames), path_provider, uuid, intl, flutter_localizations.
For export later, the plan is ffmpeg_kit_flutter_new (the maintained fork; the original ffmpeg_kit was retired).

## Folders
- `lib/main.dart` app start
- `lib/theme.dart` colours
- `lib/l10n` Arabic and English text (`app_ar.arb`, `app_en.arb`)
- `lib/models` project data
- `lib/services` saving projects, media files, thumbnails
- `lib/screens` tab bar and home
- `lib/editor` editor screen, playback controller, timeline, toolbar
- `test` model tests
