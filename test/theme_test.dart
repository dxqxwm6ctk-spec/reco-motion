import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/main.dart';
import 'package:kadr/services/project_store.dart';
import 'package:kadr/services/theme_setting.dart';
import 'package:kadr/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the app is black, turns light from the menu, and can follow the phone', (tester) async {
    final theme = ThemeSetting();
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(KadrApp(store: ProjectStore(), theme: theme));
    await tester.pumpAndSettle();

    Color page() => Theme.of(tester.element(find.text('New project'))).scaffoldBackgroundColor;
    Color? plus() => tester.widget<Icon>(find.byIcon(Icons.add)).color;
    SystemUiOverlayStyle bars() =>
        tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first).value;

    expect(page(), const Color(0xFF000000));
    expect(plus(), KadrPalette.dark.onAccent);
    expect(bars().statusBarIconBrightness, Brightness.light);

    Future<void> choose(String name) async {
      await tester.tap(find.byTooltip('Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    await choose('Light');
    expect(page(), KadrPalette.light.bg);
    expect(plus(), KadrPalette.light.onAccent);
    expect(bars().statusBarIconBrightness, Brightness.dark);

    await choose('Same as phone');
    expect(page(), KadrPalette.light.bg);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(page(), KadrPalette.dark.bg);
    expect(plus(), KadrPalette.dark.onAccent);
  });
}
