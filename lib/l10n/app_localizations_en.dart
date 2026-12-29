// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'RECO MOTION';

  @override
  String get importing => 'Importing…';

  @override
  String get newProject => 'New project';

  @override
  String get projects => 'Projects';

  @override
  String get noProjects => 'Your projects will appear here.';

  @override
  String get delete => 'Delete';

  @override
  String get project => 'Project';

  @override
  String get text => 'Text';

  @override
  String get close => 'Close';

  @override
  String get export => 'Export';

  @override
  String get addVideoToStart => 'Add a video or photo to start';

  @override
  String get undo => 'Undo';

  @override
  String get redo => 'Redo';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get done => 'Done';

  @override
  String get duration => 'Duration';

  @override
  String get backToTools => 'Back to tools';

  @override
  String get split => 'Split';

  @override
  String get music => 'Music';

  @override
  String get voiceover => 'Voiceover';

  @override
  String get edit => 'Edit';

  @override
  String get addMedia => 'Add media';

  @override
  String get addMusic => 'Add music';

  @override
  String get addVoiceover => 'Add voiceover';

  @override
  String get addText => 'Add text';

  @override
  String get voiceoverTrack => 'Voiceover track';

  @override
  String get musicTrack => 'Music track';

  @override
  String get textTrack => 'Text track';

  @override
  String get cannotSplit => 'Move the playhead inside a clip to split it.';

  @override
  String get tagline => 'Your Vision. Your Motion.';

  @override
  String get exporting => 'Exporting…';

  @override
  String get exportSaved => 'Saved to your gallery.';

  @override
  String get exportFailed => 'The video could not be exported.';

  @override
  String get photosDenied =>
      'Allow RECO MOTION to add to Photos in Settings, then export again.';

  @override
  String get cancel => 'Cancel';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get linkFailed => 'The page could not be opened.';

  @override
  String get captionsTrack => 'Captions track';

  @override
  String get autoCaptions => 'Auto captions';

  @override
  String get captions => 'Captions';

  @override
  String get speed => 'Speed';

  @override
  String get volume => 'Volume';

  @override
  String get filter => 'Filter';

  @override
  String get transition => 'Transition';

  @override
  String get moveEarlier => 'Move earlier';

  @override
  String get moveLater => 'Move later';

  @override
  String get format => 'Format';

  @override
  String get fillFrame => 'Fill the frame';

  @override
  String get fillFrameHint => 'Cuts the edges instead of showing black bars.';

  @override
  String get shapeOriginal => 'Original';

  @override
  String get lookNone => 'None';

  @override
  String get lookVivid => 'Vivid';

  @override
  String get lookWarm => 'Warm';

  @override
  String get lookCool => 'Cool';

  @override
  String get lookMono => 'B&W';

  @override
  String get lookVintage => 'Vintage';

  @override
  String get lookDrama => 'Drama';

  @override
  String get transitionNone => 'None';

  @override
  String get transitionFade => 'Fade';

  @override
  String get transitionFlash => 'Flash';

  @override
  String get transitionZoom => 'Zoom';

  @override
  String get transitionFirst =>
      'Transitions go between two clips. Select a later clip.';

  @override
  String get size => 'Size';

  @override
  String get textBox => 'Background';

  @override
  String get color => 'Color';

  @override
  String get rename => 'Rename';

  @override
  String get duplicate => 'Duplicate';

  @override
  String get share => 'Share';

  @override
  String copyOf(String name) {
    return '$name copy';
  }

  @override
  String get recordVoice => 'Record your voice';

  @override
  String get chooseFile => 'Choose an audio file';

  @override
  String get recordHint => 'The video plays without sound while you talk.';

  @override
  String get startRecording => 'Start recording';

  @override
  String get stopRecording => 'Stop';

  @override
  String get recording => 'Recording';

  @override
  String get micDenied =>
      'Allow RECO MOTION to use the microphone in Settings.';

  @override
  String get recordFailed => 'The recording did not work. Try again.';

  @override
  String get captionsHint =>
      'Your phone writes down what is said. The sound never leaves it.';

  @override
  String get captionsAuto => 'Detect';

  @override
  String get captionsFast => 'Fast';

  @override
  String get captionsAccurate => 'More accurate, better for Arabic';

  @override
  String get captionsReady => 'Ready';

  @override
  String captionsDownloadSize(int mb) {
    return 'Downloads $mb MB once';
  }

  @override
  String get captionsStart => 'Write captions';

  @override
  String get captionsAgain => 'Write again and replace';

  @override
  String get captionsDelete => 'Delete all captions';

  @override
  String get captionsDownloading => 'Downloading the speech model…';

  @override
  String get captionsListening => 'Writing captions…';

  @override
  String get captionsNoSpeech => 'No speech was found.';

  @override
  String get captionsFailed => 'The captions could not be written.';

  @override
  String get captionsDownloadFailed =>
      'The download failed. Check the internet connection and free space.';

  @override
  String get appearance => 'Appearance';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystem => 'Same as phone';
}
