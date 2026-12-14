import 'package:flutter/widgets.dart';

import 'app_icons.dart';
import 'app_theme.dart';

class NavDestination {
  const NavDestination({required this.label, required this.icon, required this.activeIcon});

  /// Used for accessibility (the bar shows icons only).
  final String label;

  /// Phosphor `regular` weight, shown when inactive.
  final IconData icon;

  /// Phosphor `fill` weight, shown inside the white circle when active.
  final IconData activeIcon;
}

/// The four primary tabs.
final kMainDestinations = <NavDestination>[
  NavDestination(label: 'Live', icon: AppIcon.microphone.regular, activeIcon: AppIcon.microphone.fill),
  NavDestination(label: 'History', icon: AppIcon.history.regular, activeIcon: AppIcon.history.fill),
  NavDestination(label: 'AI', icon: AppIcon.sparkle.regular, activeIcon: AppIcon.sparkle.fill),
  NavDestination(label: 'Lab', icon: AppIcon.flask.regular, activeIcon: AppIcon.flask.fill),
];

/// Floating `#141416` capsule. The active tab is a white circle with a filled
/// icon that slides between tabs (240 ms, easeOutCubic).
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    this.destinations,
    required this.currentIndex,
    required this.onChanged,
  });

  /// Defaults to [kMainDestinations].
  final List<NavDestination>? destinations;
  final int currentIndex;
  final ValueChanged<int> onChanged;

  static const double _item = 56;
  static const double _gap = 4;
  static const double _inset = 6;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dest = destinations ?? kMainDestinations;
    final n = dest.length;
    final width = _inset * 2 + n * _item + (n - 1) * _gap;
    final duration = AppMotion.of(context);

    return Semantics(
      container: true,
      label: 'Main navigation',
      child: Container(
        width: width,
        height: _item + _inset * 2,
        decoration: BoxDecoration(
          color: c.obsidian,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          boxShadow: const [
            BoxShadow(color: Color(0x40141416), blurRadius: 28, offset: Offset(0, 12)),
          ],
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: duration,
              curve: AppMotion.curve,
              left: _inset + currentIndex * (_item + _gap),
              top: _inset,
              width: _item,
              height: _item,
              child: DecoratedBox(
                decoration: BoxDecoration(color: c.onObsidian, shape: BoxShape.circle),
              ),
            ),
            for (var i = 0; i < n; i++)
              Positioned(
                left: _inset + i * (_item + _gap),
                top: _inset,
                width: _item,
                height: _item,
                child: Semantics(
                  button: true,
                  selected: i == currentIndex,
                  label: dest[i].label,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: duration,
                        child: Icon(
                          i == currentIndex ? dest[i].activeIcon : dest[i].icon,
                          key: ValueKey(i == currentIndex),
                          size: 24,
                          color: i == currentIndex ? c.obsidian : c.onObsidianMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
