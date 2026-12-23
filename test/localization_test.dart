import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/l10n/app_localizations.dart';
import 'package:kadr/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('menus, dialogs and text fields work in $locale', (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: kadrLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(children: [
              PopupMenuButton<int>(itemBuilder: (_) => const [], child: const Text('menu')),
              const TextField(),
              TextButton(
                onPressed: () => showDialog<void>(context: context, builder: (_) => const AlertDialog(title: Text('dialog'))),
                child: const Text('open'),
              ),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('dialog'), findsOneWidget);
    });
  }
}
