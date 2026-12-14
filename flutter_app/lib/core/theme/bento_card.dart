import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import 'app_theme.dart';

enum BentoSurface {
  /// Opaque white card.
  solid,

  /// 82% white with a backdrop blur (sigma 18). Use sparingly: each one costs a blur pass.
  glass,

  /// Dark `#141416` hero surface (active recording, primary CTAs).
  obsidian,

  /// Quiet tinted fill for cards nested inside another card.
  inset,
}

/// Bento container. Outer cards use a 28 px radius and 20 px padding; nested
/// cards use [BentoCard.inner] (20 px radius). Tappable cards press in slightly.
class BentoCard extends StatefulWidget {
  const BentoCard({
    super.key,
    required this.child,
    this.surface = BentoSurface.solid,
    this.padding = const EdgeInsets.all(AppSpace.cardPadding),
    this.radius = AppRadius.card,
    this.onTap,
    this.semanticLabel,
  });

  /// A nested card: 20 px radius, quiet fill, tighter padding.
  const BentoCard.inner({
    super.key,
    required this.child,
    this.surface = BentoSurface.inset,
    this.padding = const EdgeInsets.all(AppSpace.s16),
    this.onTap,
    this.semanticLabel,
  }) : radius = AppRadius.inner;

  final Widget child;
  final BentoSurface surface;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<BentoCard> createState() => _BentoCardState();
}

class _BentoCardState extends State<BentoCard> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (widget.onTap != null && _pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(widget.radius);

    final Widget content = Padding(padding: widget.padding, child: widget.child);
    Widget card;
    switch (widget.surface) {
      case BentoSurface.glass:
        card = DecoratedBox(
          decoration: BoxDecoration(borderRadius: radius, boxShadow: _shadow(c)),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.glass,
                  borderRadius: radius,
                  border: Border.all(color: c.glassBorder),
                ),
                child: content,
              ),
            ),
          ),
        );
      case BentoSurface.obsidian:
        card = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c.obsidianRaised, c.obsidian],
            ),
            border: Border.all(color: const Color(0x14FFFFFF)),
            boxShadow: const [
              BoxShadow(color: Color(0x33141416), blurRadius: 32, offset: Offset(0, 14)),
            ],
          ),
          child: content,
        );
      case BentoSurface.inset:
        card = DecoratedBox(
          decoration: BoxDecoration(color: c.inset, borderRadius: radius),
          child: content,
        );
      case BentoSurface.solid:
        card = DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: radius,
            border: Border.all(color: c.hairline),
            boxShadow: _shadow(c),
          ),
          child: content,
        );
    }

    if (widget.onTap == null) {
      return Semantics(container: true, label: widget.semanticLabel, child: card);
    }
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1,
          duration: AppMotion.of(context, AppMotion.tap),
          curve: AppMotion.curve,
          child: card,
        ),
      ),
    );
  }

  List<BoxShadow> _shadow(AppColors c) => const [
        BoxShadow(color: Color(0x0F141416), blurRadius: 24, offset: Offset(0, 8)),
      ];
}
