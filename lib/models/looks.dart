/// Shape of the finished video. [original] follows the first clip.
enum FrameShape {
  original(null),
  portrait(9 / 16),
  square(1),
  landscape(16 / 9),
  feed(4 / 5);

  const FrameShape(this.aspect);

  /// Width / height.
  final double? aspect;
}

/// A colour filter: three rows (red, green, blue) of red, green, blue and offset,
/// for colours from 0 to 1. The preview and both exporters use these same numbers.
enum Look {
  none([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]),
  vivid([1.35, -0.25, -0.05, -0.02, -0.1, 1.2, -0.05, -0.02, -0.1, -0.25, 1.4, -0.02]),
  warm([1.1, 0.03, 0, 0.02, 0, 1.02, 0, 0.005, 0, 0, 0.84, 0]),
  cool([0.88, 0, 0, 0, 0, 1, 0.02, 0.005, 0, 0.03, 1.12, 0.02]),
  mono([0.2126, 0.7152, 0.0722, 0, 0.2126, 0.7152, 0.0722, 0, 0.2126, 0.7152, 0.0722, 0]),
  vintage([0.72, 0.24, 0.06, 0.05, 0.12, 0.72, 0.06, 0.04, 0.1, 0.2, 0.52, 0.06]),
  drama([1.18, 0.12, 0.02, -0.13, 0.04, 1.26, 0.02, -0.13, 0.04, 0.12, 1.16, -0.13]);

  const Look(this.matrix);

  final List<double> matrix;

  /// The same numbers the way Flutter's `ColorFilter.matrix` wants them.
  List<double> get flutterMatrix => [
        for (var row = 0; row < 3; row++) ...[...matrix.sublist(row * 4, row * 4 + 3), 0, matrix[row * 4 + 3] * 255],
        0, 0, 0, 1, 0,
      ];
}

enum ClipTransition { none, fade, flash, zoom }

/// One transition on the timeline: it grows from [start] to [cut] and fades until [end].
class TransitionSpan {
  const TransitionSpan({required this.kind, required this.start, required this.cut, required this.end});

  final ClipTransition kind;
  final double start;
  final double cut;
  final double end;

  /// 0 when nothing shows, 1 at the cut.
  double amountAt(double time) {
    if (time <= start || time >= end) return 0;
    return time < cut ? (time - start) / (cut - start) : (end - time) / (end - cut);
  }

  /// How much the picture is enlarged by a zoom of [amount]. The exporters use the same formula.
  static double zoomScale(double amount) => 1 + 0.5 * amount * amount;
}
