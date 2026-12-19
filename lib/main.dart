import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'screens/root_screen.dart';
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
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: RootScreen(store: store),
    );
  }
}
