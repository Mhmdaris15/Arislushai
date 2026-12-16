import 'package:flutter/widgets.dart';

import 'app_theme.dart';

/// Page shell: pastel "soft aura" mesh behind the content, safe-area handling,
/// an optional floating bottom bar, and a default text style (there is no
/// Material `Scaffold` to provide one).
///
/// The aura is painted with radial gradients instead of a blur filter: it looks
/// the same, costs almost nothing, and cannot show rectangular seams. It is
/// static and isolated in its own repaint boundary so it never competes with
/// the speech-recognition threads.
class AuraScaffold extends StatelessWidget {
  const AuraScaffold({
    super.key,
    required this.body,
    this.floatingBar,
    this.bodyPadding = const EdgeInsets.symmetric(horizontal: AppSpace.s16),
  });

  final Widget body;

  /// Pinned above the bottom safe area, centered (e.g. a [FloatingNavBar]).
  final Widget? floatingBar;
  final EdgeInsetsGeometry bodyPadding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DefaultTextStyle(
      style: context.type.body,
      child: ColoredBox(
        color: colors.canvas,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _AuraPainter(
                  base: colors.canvas,
                  lavender: colors.auraLavender,
                  peach: colors.auraPeach,
                  mint: colors.auraMint,
                ),
              ),
            ),
            SafeArea(
              bottom: floatingBar == null,
              child: Padding(padding: bodyPadding, child: body),
            ),
            if (floatingBar != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.paddingOf(context).bottom + AppSpace.s16,
                child: Center(child: floatingBar),
              ),
          ],
        ),
      ),
    );
  }
}

class _AuraPainter extends CustomPainter {
  const _AuraPainter({required this.base, required this.lavender, required this.peach, required this.mint});

  final Color base;
  final Color lavender;
  final Color peach;
  final Color mint;

  void _blob(Canvas canvas, Size size, Color color, Offset centerFraction, double radiusFraction) {
    final center = Offset(size.width * centerFraction.dx, size.height * centerFraction.dy);
    final radius = size.shortestSide * radiusFraction;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color,
          color.withValues(alpha: color.a * 0.55),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.5, 1],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    // Lavender top-left, mint upper-right, peach lower-right (matches the reference's diagonal wash).
    _blob(canvas, size, lavender, const Offset(0.1, 0.06), 1.05);
    _blob(canvas, size, mint, const Offset(0.95, 0.30), 0.85);
    _blob(canvas, size, peach, const Offset(0.85, 0.78), 1.0);
    _blob(canvas, size, lavender, const Offset(0.05, 0.95), 0.7);
  }

  @override
  bool shouldRepaint(_AuraPainter old) =>
      base != old.base || lavender != old.lavender || peach != old.peach || mint != old.mint;
}
