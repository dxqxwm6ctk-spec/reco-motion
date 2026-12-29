import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// Light, dark or like the phone. Dark until the user chooses. Saved to `settings.json`.
class ThemeSetting extends ValueNotifier<ThemeMode> {
  ThemeSetting() : super(ThemeMode.dark);

  Future<File> get _file async => File('${(await getApplicationDocumentsDirectory()).path}/settings.json');

  Future<void> load() async {
    try {
      final file = await _file;
      if (!await file.exists()) return;
      final raw = jsonDecode(await file.readAsString());
      value = ThemeMode.values.asNameMap()[raw is Map ? raw['theme'] : null] ?? value;
    } catch (e) {
      debugPrint('Could not read settings: $e');
    }
  }

  Future<void> choose(ThemeMode mode) async {
    value = mode;
    try {
      await (await _file).writeAsString(jsonEncode({'theme': mode.name}), flush: true);
    } catch (e) {
      debugPrint('Could not save settings: $e');
    }
  }
}
