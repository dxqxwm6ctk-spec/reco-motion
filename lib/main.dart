import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'screens/home_screen.dart';
import 'services/media_library.dart';
import 'services/project_store.dart';
import 'services/theme_setting.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MediaLibrary.init();
  final store = ProjectStore();
  await store.load();
  final theme = ThemeSetting();
  await theme.load();
  runApp(KadrApp(store: store, theme: theme));
}

/// The generated list in AppLocalizations uses the old Material library, which has
/// no Arabic texts for material_ui widgets, so menus and dialogs broke in Arabic.
const kadrLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

class KadrApp extends StatefulWidget {
  const KadrApp({super.key, required this.store, required this.theme});

  final ProjectStore store;
  final ThemeSetting theme;

  @override
  State<KadrApp> createState() => _KadrAppState();
}

class _KadrAppState extends State<KadrApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.theme.addListener(_apply);
    KadrColors.palette = _palette;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.theme.removeListener(_apply);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _apply();

  bool get _dark => switch (widget.theme.value) {
        ThemeMode.light => false,
        ThemeMode.dark => true,
        ThemeMode.system => WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
      };

  KadrPalette get _palette => _dark ? KadrPalette.dark : KadrPalette.light;

  /// Screens read [KadrColors] directly, so all of them are rebuilt. They keep their state:
  /// the phone can turn dark while a video is being edited.
  void _apply() {
    KadrColors.palette = _palette;
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    rebuild(context as Element);
  }

  @override
  Widget build(BuildContext context) {
    final bars = _dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: bars.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: KadrColors.bg),
      child: MaterialApp(
        onGenerateTitle: (context) => AppLocalizations.of(context).appName,
        debugShowCheckedModeBanner: false,
        theme: buildKadrTheme(_dark ? Brightness.dark : Brightness.light),
        // The palette changes at once, so the theme must not fade behind it.
        themeAnimationDuration: Duration.zero,
        localizationsDelegates: kadrLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(store: widget.store, theme: widget.theme),
      ),
    );
  }
}
