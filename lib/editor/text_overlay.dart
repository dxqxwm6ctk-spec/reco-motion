import 'dart:math' as math;

import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart';

import '../models/project.dart';

/// Paints text and captions over a video frame.
///
/// The preview and the exporter both use this, and every size is relative to
/// the frame, so the exported video looks like the preview.
class TextOverlayPainter extends CustomPainter {
  const TextOverlayPainter({required this.texts, required this.captions, this.selectedId});

  /// Shown from the top of the frame down, until the user moves them.
  final List<TextItem> texts;

  /// Shown at the bottom of the frame.
  final List<TextItem> captions;

  /// Gets an outline. Only used in the preview.
  final String? selectedId;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = _unit(size);
    for (final p in _place(size)) {
      if (p.item.boxed) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(p.rect, Radius.circular(6 * unit)),
          Paint()..color = const Color(0xA6000000),
        );
      }
      p.painter.paint(canvas, p.rect.topLeft + _padding(p.item, unit).topLeft);
      p.painter.dispose();
      if (p.item.id == selectedId) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(p.rect.inflate(3 * unit), Radius.circular(6 * unit)),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * unit,
        );
      }
    }
  }

  /// Where each text is in a frame of [size], in drawing order.
  List<(TextItem, Rect)> rects(Size size) {
    final result = <(TextItem, Rect)>[];
    for (final p in _place(size)) {
      result.add((p.item, p.rect));
      p.painter.dispose();
    }
    return result;
  }

  static double _unit(Size size) => math.min(size.width, size.height) / 270;

  static EdgeInsets _padding(TextItem item, double unit) =>
      item.boxed ? EdgeInsets.symmetric(horizontal: 8 * unit, vertical: 3 * unit) : EdgeInsets.zero;

  List<_Placed> _place(Size size) {
    final unit = _unit(size);
    final margin = 20 * unit;
    final result = <_Placed>[];

    _Placed layout(TextItem item, double fontSize) {
      final padding = _padding(item, unit);
      final painter = _layout(item, fontSize * item.size * unit, unit,
          math.max(0.0, size.width - margin * 2 - padding.horizontal));
      return _Placed(item, painter, Offset.zero & padding.inflateSize(painter.size));
    }

    var y = margin;
    for (final item in texts) {
      final p = layout(item, 22);
      if (item.x != null && item.y != null) {
        p.rect = Rect.fromCenter(
          center: Offset(item.x! * size.width, item.y! * size.height),
          width: p.rect.width,
          height: p.rect.height,
        );
      } else {
        p.rect = p.rect.shift(Offset((size.width - p.rect.width) / 2, y));
        y += p.rect.height;
      }
      result.add(p);
    }

    y = size.height - margin;
    for (final item in captions.reversed) {
      final p = layout(item, 17);
      y -= p.rect.height;
      p.rect = p.rect.shift(Offset((size.width - p.rect.width) / 2, y));
      result.add(p);
    }
    return result;
  }

  static TextPainter _layout(TextItem item, double fontSize, double unit, double maxWidth) => TextPainter(
        text: TextSpan(
          text: item.text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: Color(item.color),
            shadows: [Shadow(color: Colors.black54, blurRadius: 4 * unit, offset: Offset(0, unit))],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: Bidi.detectRtlDirectionality(item.text) ? TextDirection.rtl : TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

  @override
  bool shouldRepaint(TextOverlayPainter old) => true;
}

class _Placed {
  _Placed(this.item, this.painter, this.rect);

  final TextItem item;
  final TextPainter painter;
  Rect rect;
}
