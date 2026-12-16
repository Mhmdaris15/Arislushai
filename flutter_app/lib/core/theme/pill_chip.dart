import 'package:flutter/widgets.dart';

import 'app_theme.dart';

/// Stadium-shaped selector. Selected chips use the butter-yellow accent with dark ink.
/// Minimum height is 44 px so it is a comfortable touch target.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.leading,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bg = selected ? c.accent : c.glass;
    final border = selected ? const Color(0x1F141416) : c.hairline;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context),
          curve: AppMotion.curve,
          constraints: const BoxConstraints(minHeight: 44),
          // No alignment here: an aligned Container fills its width, which stretches chips in a Wrap.
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: AppSpace.s8)],
              Text(label, style: context.type.chip.copyWith(color: selected ? c.onAccent : c.ink)),
            ],
          ),
        ),
      ),
    );
  }
}
