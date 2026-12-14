import 'package:flutter/widgets.dart';

/// Rounded vertical bars for the live input level. [levels] are 0..1, oldest first.
class AmplitudeBars extends StatelessWidget {
  const AmplitudeBars({
    super.key,
    required this.levels,
    required this.color,
    this.height = 36,
    this.barWidth = 4,
    this.gap = 4,
  });

  final List<double> levels;
  final Color color;
  final double height;
  final double barWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(levels.length * (barWidth + gap) - gap, height),
          painter: _BarsPainter(levels, color, barWidth, gap),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.levels, this.color, this.barWidth, this.gap);

  final List<double> levels;
  final Color color;
  final double barWidth;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var i = 0; i < levels.length; i++) {
      final h = (levels[i].clamp(0.0, 1.0) * size.height).clamp(barWidth, size.height);
      final x = i * (barWidth + gap);
      final y = (size.height - h) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, barWidth, h), Radius.circular(barWidth / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.levels != levels || old.color != color;
}
