import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'RECO MOTION'**
  String get appName;

  /// No description provided for @importing.
  ///
  /// In en, this message translates to:
  /// **'Importing…'**
  String get importing;

  /// No description provided for @newProject.
  ///
  /// In en, this message translates to:
  /// **'New project'**
  String get newProject;

  /// No description provided for @projects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get projects;

  /// No description provided for @noProjects.
  ///
  /// In en, this message translates to:
  /// **'Your projects will appear here.'**
  String get noProjects;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @project.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get project;

  /// No description provided for @text.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get text;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @addVideoToStart.
  ///
  /// In en, this message translates to:
  /// **'Add a video or photo to start'**
  String get addVideoToStart;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @redo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redo;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @duration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get duration;

  /// No description provided for @backToTools.
  ///
  /// In en, this message translates to:
  /// **'Back to tools'**
  String get backToTools;

  /// No description provided for @split.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get split;

  /// No description provided for @music.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get music;

  /// No description provided for @voiceover.
  ///
  /// In en, this message translates to:
  /// **'Voiceover'**
  String get voiceover;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @addMedia.
  ///
  /// In en, this message translates to:
  /// **'Add media'**
  String get addMedia;

  /// No description provided for @addMusic.
  ///
  /// In en, this message translates to:
  /// **'Add music'**
  String get addMusic;

  /// No description provided for @addVoiceover.
  ///
  /// In en, this message translates to:
  /// **'Add voiceover'**
  String get addVoiceover;

  /// No description provided for @addText.
  ///
  /// In en, this message translates to:
  /// **'Add text'**
  String get addText;

  /// No description provided for @voiceoverTrack.
  ///
  /// In en, this message translates to:
  /// **'Voiceover track'**
  String get voiceoverTrack;

  /// No description provided for @musicTrack.
  ///
  /// In en, this message translates to:
  /// **'Music track'**
  String get musicTrack;

  /// No description provided for @textTrack.
  ///
  /// In en, this message translates to:
  /// **'Text track'**
  String get textTrack;

  /// No description provided for @cannotSplit.
  ///
  /// In en, this message translates to:
  /// **'Move the playhead inside a clip to split it.'**
  String get cannotSplit;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Your Vision. Your Motion.'**
  String get tagline;

  /// No description provided for @exporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting…'**
  String get exporting;

  /// No description provided for @exportSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to your gallery.'**
  String get exportSaved;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'The video could not be exported.'**
  String get exportFailed;

  /// No description provided for @photosDenied.
  ///
  /// In en, this message translates to:
  /// **'Allow RECO MOTION to add to Photos in Settings, then export again.'**
  String get photosDenied;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @linkFailed.
  ///
  /// In en, this message translates to:
  /// **'The page could not be opened.'**
  String get linkFailed;

  /// No description provided for @captionsTrack.
  ///
  /// In en, this message translates to:
  /// **'Captions track'**
  String get captionsTrack;

  /// No description provided for @autoCaptions.
  ///
  /// In en, this message translates to:
  /// **'Auto captions'**
  String get autoCaptions;

  /// No description provided for @captions.
  ///
  /// In en, this message translates to:
  /// **'Captions'**
  String get captions;

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @volume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get volume;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @transition.
  ///
  /// In en, this message translates to:
  /// **'Transition'**
  String get transition;

  /// No description provided for @moveEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get moveEarlier;

  /// No description provided for @moveLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get moveLater;

  /// No description provided for @format.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get format;

  /// No description provided for @fillFrame.
  ///
  /// In en, this message translates to:
  /// **'Fill the frame'**
  String get fillFrame;

  /// No description provided for @fillFrameHint.
  ///
  /// In en, this message translates to:
  /// **'Cuts the edges instead of showing black bars.'**
  String get fillFrameHint;

  /// No description provided for @shapeOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get shapeOriginal;

  /// No description provided for @lookNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get lookNone;

  /// No description provided for @lookVivid.
  ///
  /// In en, this message translates to:
  /// **'Vivid'**
  String get lookVivid;

  /// No description provided for @lookWarm.
  ///
  /// In en, this message translates to:
  /// **'Warm'**
  String get lookWarm;

  /// No description provided for @lookCool.
  ///
  /// In en, this message translates to:
  /// **'Cool'**
  String get lookCool;

  /// No description provided for @lookMono.
  ///
  /// In en, this message translates to:
  /// **'B&W'**
  String get lookMono;

  /// No description provided for @lookVintage.
  ///
  /// In en, this message translates to:
  /// **'Vintage'**
  String get lookVintage;

  /// No description provided for @lookDrama.
  ///
  /// In en, this message translates to:
  /// **'Drama'**
  String get lookDrama;

  /// No description provided for @transitionNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get transitionNone;

  /// No description provided for @transitionFade.
  ///
  /// In en, this message translates to:
  /// **'Fade'**
  String get transitionFade;

  /// No description provided for @transitionFlash.
  ///
  /// In en, this message translates to:
  /// **'Flash'**
  String get transitionFlash;

  /// No description provided for @transitionZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get transitionZoom;

  /// No description provided for @transitionFirst.
  ///
  /// In en, this message translates to:
  /// **'Transitions go between two clips. Select a later clip.'**
  String get transitionFirst;

  /// No description provided for @size.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get size;

  /// No description provided for @textBox.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get textBox;

  /// No description provided for @color.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get color;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicate;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @copyOf.
  ///
  /// In en, this message translates to:
  /// **'{name} copy'**
  String copyOf(String name);

  /// No description provided for @recordVoice.
  ///
  /// In en, this message translates to:
  /// **'Record your voice'**
  String get recordVoice;

  /// No description provided for @chooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose an audio file'**
  String get chooseFile;

  /// No description provided for @recordHint.
  ///
  /// In en, this message translates to:
  /// **'The video plays without sound while you talk.'**
  String get recordHint;

  /// No description provided for @startRecording.
  ///
  /// In en, this message translates to:
  /// **'Start recording'**
  String get startRecording;

  /// No description provided for @stopRecording.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopRecording;

  /// No description provided for @recording.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get recording;

  /// No description provided for @micDenied.
  ///
  /// In en, this message translates to:
  /// **'Allow RECO MOTION to use the microphone in Settings.'**
  String get micDenied;

  /// No description provided for @recordFailed.
  ///
  /// In en, this message translates to:
  /// **'The recording did not work. Try again.'**
  String get recordFailed;

  /// No description provided for @captionsHint.
  ///
  /// In en, this message translates to:
  /// **'Your phone writes down what is said. The sound never leaves it.'**
  String get captionsHint;

  /// No description provided for @captionsAuto.
  ///
  /// In en, this message translates to:
  /// **'Detect'**
  String get captionsAuto;

  /// No description provided for @captionsFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get captionsFast;

  /// No description provided for @captionsAccurate.
  ///
  /// In en, this message translates to:
  /// **'More accurate, better for Arabic'**
  String get captionsAccurate;

  /// No description provided for @captionsReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get captionsReady;

  /// No description provided for @captionsDownloadSize.
  ///
  /// In en, this message translates to:
  /// **'Downloads {mb} MB once'**
  String captionsDownloadSize(int mb);

  /// No description provided for @captionsStart.
  ///
  /// In en, this message translates to:
  /// **'Write captions'**
  String get captionsStart;

  /// No description provided for @captionsAgain.
  ///
  /// In en, this message translates to:
  /// **'Write again and replace'**
  String get captionsAgain;

  /// No description provided for @captionsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete all captions'**
  String get captionsDelete;

  /// No description provided for @captionsDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading the speech model…'**
  String get captionsDownloading;

  /// No description provided for @captionsListening.
  ///
  /// In en, this message translates to:
  /// **'Writing captions…'**
  String get captionsListening;

  /// No description provided for @captionsNoSpeech.
  ///
  /// In en, this message translates to:
  /// **'No speech was found.'**
  String get captionsNoSpeech;

  /// No description provided for @captionsFailed.
  ///
  /// In en, this message translates to:
  /// **'The captions could not be written.'**
  String get captionsFailed;

  /// No description provided for @captionsDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'The download failed. Check the internet connection and free space.'**
  String get captionsDownloadFailed;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'Same as phone'**
  String get themeSystem;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
