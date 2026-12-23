import 'dart:math' as math;

import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart';

/// Paints text and captions over a video frame.
///
/// The preview and the exporter both use this, and every size is relative to
/// the frame, so the exported video looks like the preview.
class TextOverlayPainter extends CustomPainter {
  const TextOverlayPainter({required this.texts, required this.captions});

  /// Shown from the top of the frame down.
  final List<String> texts;

  /// Shown at the bottom of the frame.
  final List<String> captions;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width, size.height) / 270;
    final margin = 20 * unit;
    final maxWidth = math.max(0.0, size.width - margin * 2);

    var y = margin;
    for (final text in texts) {
      final p = _layout(text, 22 * unit, unit, maxWidth);
      p.paint(canvas, Offset((size.width - p.width) / 2, y));
      y += p.height;
      p.dispose();
    }

    y = size.height - margin;
    for (final text in captions.reversed) {
      final p = _layout(text, 17 * unit, unit, maxWidth);
      y -= p.height;
      p.paint(canvas, Offset((size.width - p.width) / 2, y));
      p.dispose();
    }
  }

  TextPainter _layout(String text, double fontSize, double unit, double maxWidth) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            shadows: [Shadow(color: Colors.black54, blurRadius: 4 * unit, offset: Offset(0, unit))],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

  @override
  bool shouldRepaint(TextOverlayPainter old) => true;
}
