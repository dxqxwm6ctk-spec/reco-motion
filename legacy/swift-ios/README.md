# Kadr (كادر) · iOS video editor

SwiftUI + AVFoundation. iOS 17+. Arabic (Modern Standard) and English, right-to-left handled by the system.

## Open in Xcode
1. Open `Kadr.xcodeproj` with Xcode 16 or newer.
2. Target **Kadr** → **Signing & Capabilities** → pick your Team, and change the Bundle Identifier (`com.kadr.editor`) to your own.
3. Run on an iPhone or the simulator.

If the project does not open, install XcodeGen (`brew install xcodegen`) and run `xcodegen` in this folder to make a new `Kadr.xcodeproj` from `project.yml`.

To see the Arabic interface: Edit Scheme → Run → Options → App Language → Arabic.

## What works now
- Home: new project from Photos (several videos at once), project grid with thumbnails, delete by long press. Projects are saved on the device.
- Editor: preview player (tap to play or pause), time, undo and redo.
- Multi-track timeline: video (frame strips), voiceover, music, text, captions. Fixed centre playhead, drag to scrub, pinch to zoom, tap a clip to select it, "+" to add more videos.
- Tools: split at playhead, delete clip, add music or voiceover from Files (mixed into playback), add and edit text (shown on the preview).

## Not built yet (shows "Coming soon")
Export, auto captions (Speech framework), auto cut, beat sync, effects, filters, speed, voice recording, real audio waveforms, mixed video orientations.

## Folders
- `Kadr/App` app entry and tab bar
- `Kadr/Design` colours (dark + lavender), logo, shared buttons
- `Kadr/Models` project data
- `Kadr/Storage` saving projects, media files, thumbnails
- `Kadr/Home` home screen
- `Kadr/Editor` editor, player, toolbar; `Timeline/` the multi-track timeline
- `Kadr/Resources` assets and `Localizable.xcstrings` (Arabic strings)
