import 'package:material_ui/material_ui.dart';

/// One set of app colours. Light follows store/design/editor-v2/c-light. Dark is black with the
/// accent and track colours of b-navy.
class KadrPalette {
  const KadrPalette({
    required this.bg,
    required this.surface,
    required this.sheet,
    required this.line,
    required this.lane,
    required this.stage,
    required this.accent,
    required this.onAccent,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.danger,
    required this.voiceFill,
    required this.voiceStroke,
    required this.voiceLabel,
    required this.musicFill,
    required this.musicStroke,
    required this.musicLabel,
    required this.textTrack,
    required this.onTextTrack,
    required this.caption,
    required this.onCaption,
  });

  static const light = KadrPalette(
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFECEEF3),
    sheet: Color(0xFFFFFFFF),
    line: Color(0xFFD9DCE4),
    lane: Color(0xFFF3F4F7),
    stage: Color(0xFFE3E5EB),
    accent: Color(0xFF4A3AFF),
    onAccent: Color(0xFFFFFFFF),
    text: Color(0xFF14161F),
    textSecondary: Color(0xFF5A6070),
    textMuted: Color(0xFF6B7181),
    danger: Color(0xFFC21C3D),
    voiceFill: Color(0xFFD8E7FB),
    voiceStroke: Color(0xFF1C6FD4),
    voiceLabel: Color(0xFF0D3F7D),
    musicFill: Color(0xFFD6F2E4),
    musicStroke: Color(0xFF0C9A60),
    musicLabel: Color(0xFF07532F),
    textTrack: Color(0xFFF2B01E),
    onTextTrack: Color(0xFF1C1503),
    caption: Color(0xFFD6277E),
    onCaption: Color(0xFFFFFFFF),
  );

  static const dark = KadrPalette(
    bg: Color(0xFF000000),
    surface: Color(0xFF1B1B1F),
    sheet: Color(0xFF141416),
    line: Color(0xFF27272C),
    lane: Color(0xFF0E0E10),
    stage: Color(0xFF000000),
    accent: Color(0xFF2FE6D0),
    onAccent: Color(0xFF04201C),
    text: Color(0xFFF2F2F4),
    textSecondary: Color(0xFF9A9AA2),
    textMuted: Color(0xFF7E7E87),
    danger: Color(0xFFFF6B7A),
    voiceFill: Color(0xFF113A55),
    voiceStroke: Color(0xFF5FD0FF),
    voiceLabel: Color(0xFFD8F1FF),
    musicFill: Color(0xFF22391C),
    musicStroke: Color(0xFFA5E65A),
    musicLabel: Color(0xFFE6F8D2),
    textTrack: Color(0xFFFFC84A),
    onTextTrack: Color(0xFF1A1206),
    caption: Color(0xFFFF7A6B),
    onCaption: Color(0xFF2B0A06),
  );

  final Color bg, surface, sheet, line, lane, stage, accent, onAccent, text, textSecondary, textMuted, danger, voiceFill, voiceStroke, voiceLabel, musicFill, musicStroke, musicLabel, textTrack, onTextTrack, caption, onCaption;
}

/// The colours of the theme in use. KadrApp sets [palette] and rebuilds everything when it changes.
class KadrColors {
  KadrColors._();

  static KadrPalette palette = KadrPalette.dark;

  static Color get bg => palette.bg;
  static Color get surface => palette.surface;
  static Color get sheet => palette.sheet;
  static Color get line => palette.line;
  static Color get lane => palette.lane;
  static Color get stage => palette.stage;
  static Color get accent => palette.accent;
  static Color get onAccent => palette.onAccent;
  static Color get text => palette.text;
  static Color get textSecondary => palette.textSecondary;
  static Color get textMuted => palette.textMuted;
  static Color get danger => palette.danger;
  static Color get voiceFill => palette.voiceFill;
  static Color get voiceStroke => palette.voiceStroke;
  static Color get voiceLabel => palette.voiceLabel;
  static Color get musicFill => palette.musicFill;
  static Color get musicStroke => palette.musicStroke;
  static Color get musicLabel => palette.musicLabel;
  static Color get textTrack => palette.textTrack;
  static Color get onTextTrack => palette.onTextTrack;
  static Color get caption => palette.caption;
  static Color get onCaption => palette.onCaption;
}

ThemeData buildKadrTheme([Brightness brightness = Brightness.dark]) {
  final p = brightness == Brightness.dark ? KadrPalette.dark : KadrPalette.light;
  final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: brightness).copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    surface: p.bg,
    onSurface: p.text,
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.sheet),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.surface,
      contentTextStyle: TextStyle(color: p.text),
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
