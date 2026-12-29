import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Icon over a label, used in the editor toolbar and the home quick tools.
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.color,
    this.boxed = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  /// The text colour when null.
  final Color? color;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? KadrColors.text;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: boxed ? 72 : 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (boxed)
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: KadrColors.surface, borderRadius: BorderRadius.circular(16)),
                child: Icon(icon, color: color, size: 22),
              )
            else
              Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, height: 1.2, color: boxed ? KadrColors.text : color),
            ),
          ],
        ),
      ),
    );
  }
}

/// The RECO MOTION logo: a frame with two corner brackets and a dot.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48;
    final bg = Paint()..color = KadrColors.accent;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(12 * s)), bg);

    final stroke = Paint()
      ..color = KadrColors.onAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(13 * s, 20 * s)
      ..lineTo(13 * s, 13 * s)
      ..lineTo(20 * s, 13 * s)
      ..moveTo(35 * s, 28 * s)
      ..lineTo(35 * s, 35 * s)
      ..lineTo(28 * s, 35 * s);
    canvas.drawPath(path, stroke);
    canvas.drawCircle(Offset(24 * s, 24 * s), 4.5 * s, Paint()..color = KadrColors.onAccent);
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => true;
}
