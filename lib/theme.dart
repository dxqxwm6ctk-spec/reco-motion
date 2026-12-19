import 'package:material_ui/material_ui.dart';

/// Dark + lavender palette from the approved design.
class KadrColors {
  KadrColors._();

  static const bg = Color(0xFF0A0A0C);
  static const surface = Color(0xFF1B1B1F);
  static const sheet = Color(0xFF151518);
  static const line = Color(0xFF27272C);
  static const lane = Color(0xFF141417);

  static const accent = Color(0xFFB9A6FF);
  static const onAccent = Color(0xFF0A0A0C);

  static const text = Color(0xFFF2F2F4);
  static const textSecondary = Color(0xFF9A9AA2);
  static const textMuted = Color(0xFF6E6E76);

  // One colour per timeline track type.
  static const voiceFill = Color(0xFF1B3354);
  static const voiceStroke = Color(0xFF7DB8FF);
  static const voiceLabel = Color(0xFFD6E8FF);

  static const musicFill = Color(0xFF12301F);
  static const musicStroke = Color(0xFF3DDC97);
  static const musicLabel = Color(0xFFCFF7E3);

  static const textTrack = Color(0xFFF5A524);
  static const onTextTrack = Color(0xFF1A1206);

  static const caption = Color(0xFFFF85BF);
  static const onCaption = Color(0xFF2A0A1A);
}

ThemeData buildKadrTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KadrColors.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: KadrColors.accent,
    onPrimary: KadrColors.onAccent,
    surface: KadrColors.bg,
    onSurface: KadrColors.text,
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: KadrColors.bg,
    fontFamily: null,
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: KadrColors.bg,
      indicatorColor: Color(0x33B9A6FF),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: KadrColors.sheet,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: KadrColors.surface,
      contentTextStyle: TextStyle(color: KadrColors.text),
    ),
  );
}

/// "00:12" style time label.
String timecode(double seconds) {
  final total = seconds.isFinite && seconds > 0 ? seconds.floor() : 0;
  final m = (total ~/ 60).toString().padLeft(2, '0');
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
