import 'package:flutter/widgets.dart';

import 'app_theme.dart';

enum PillButtonStyle {
  /// Butter-yellow accent: the primary action inside a dark card.
  accent,

  /// Soft grey-white: secondary action inside a dark card.
  light,

  /// The strongest contrast with the surface: obsidian in light mode, near-white in dark mode (where cards and
  /// dialogs are themselves near-obsidian).
  dark,

  /// Red: confirms something that cannot be undone, such as deleting a recording.
  danger,
}

/// Stadium button with a pressed state. Minimum height 48 px.
class PillButton extends StatefulWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = PillButtonStyle.dark,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final PillButtonStyle style;

  @override
  State<PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<PillButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (widget.onPressed != null && _pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color bg, Color fg) = switch (widget.style) {
      PillButtonStyle.accent => (c.accent, c.onAccent),
      PillButtonStyle.light => (const Color(0xFFE4E4E7), c.onAccent),
      PillButtonStyle.dark =>
        c.brightness == Brightness.dark ? (const Color(0xFFF4F4F5), c.onAccent) : (c.obsidian, c.onObsidian),
      PillButtonStyle.danger => (c.recording, const Color(0xFFFFFFFF)),
    };
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: AppMotion.of(context, AppMotion.tap),
          curve: AppMotion.curve,
          child: Opacity(
            opacity: enabled ? 1 : 0.4,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 18, color: fg),
                    const SizedBox(width: AppSpace.s8),
                  ],
                  Text(widget.label, style: context.type.chip.copyWith(color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
