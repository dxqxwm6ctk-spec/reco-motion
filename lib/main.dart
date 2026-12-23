import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'screens/home_screen.dart';
import 'services/media_library.dart';
import 'services/project_store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MediaLibrary.init();
  final store = ProjectStore();
  await store.load();
  runApp(KadrApp(store: store));
}

/// The generated list in AppLocalizations uses the old Material library, which has
/// no Arabic texts for material_ui widgets, so menus and dialogs broke in Arabic.
const kadrLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

class KadrApp extends StatelessWidget {
  const KadrApp({super.key, required this.store});

  final ProjectStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      theme: buildKadrTheme(),
      themeMode: ThemeMode.dark,
      localizationsDelegates: kadrLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: HomeScreen(store: store),
    );
  }
}
