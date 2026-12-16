import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app_theme.dart';
import 'pill_button.dart';

/// Pastel 3D illustration (Microsoft Fluent Emoji 3D, MIT). Used on empty states and setup only.
class Illustration extends StatelessWidget {
  const Illustration(this.name, {super.key, this.size = 112});

  /// File name in `assets/illustrations/` without `.png`.
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/illustrations/$name.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

/// What an empty screen says and offers: what will appear here, and how to get it.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.illustration, required this.title, required this.body, this.action});

  final String illustration;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24, vertical: AppSpace.s32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Illustration(illustration, size: 120),
              const SizedBox(height: AppSpace.s24),
              Text(title, style: t.title, textAlign: TextAlign.center),
              const SizedBox(height: AppSpace.s8),
              Text(body, style: t.bodyMuted, textAlign: TextAlign.center),
              if (action != null) ...[const SizedBox(height: AppSpace.s24), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A short confirmation above the navigation bar, e.g. "Copied". Disappears by itself.
void showToast(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) {
      final c = context.colors;
      return Positioned(
        left: AppSpace.s24,
        right: AppSpace.s24,
        bottom: MediaQuery.paddingOf(context).bottom + 104,
        child: IgnorePointer(
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: AppMotion.standard,
              curve: AppMotion.curve,
              builder: (context, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child),
              ),
              child: Semantics(
                liveRegion: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: c.obsidian, borderRadius: BorderRadius.circular(AppRadius.pill)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24, vertical: 12),
                    child: Text(message, style: context.type.body.copyWith(color: c.onObsidian)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  overlay.insert(entry);
  Timer(const Duration(milliseconds: 2400), entry.remove);
}

/// Asks before something that cannot be undone. Returns true only if [confirmLabel] was tapped.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
}) async {
  final ok = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cancel',
    barrierColor: const Color(0x66141416),
    transitionDuration: AppMotion.standard,
    pageBuilder: (context, _, _) {
      final t = context.type;
      final c = context.colors;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: DecoratedBox(
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.card)),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.title),
                    const SizedBox(height: AppSpace.s8),
                    Text(body, style: t.bodyMuted),
                    const SizedBox(height: AppSpace.s24),
                    Row(
                      children: [
                        Expanded(
                          child: PillButton(
                            label: 'Cancel',
                            style: PillButtonStyle.light,
                            onPressed: () => Navigator.of(context).pop(false),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s16),
                        Expanded(
                          child: PillButton(
                            label: confirmLabel,
                            style: PillButtonStyle.danger, // every confirmation in the app is destructive
                            onPressed: () => Navigator.of(context).pop(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: AppMotion.curve),
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0).animate(CurvedAnimation(parent: a, curve: AppMotion.curve)),
        child: child,
      ),
    ),
  );
  return ok ?? false;
}

/// The app's page transition for pushed screens (fade, 240 ms).
Route<T> fadeRoute<T>(WidgetBuilder builder) => PageRouteBuilder<T>(
  transitionDuration: AppMotion.standard,
  reverseTransitionDuration: const Duration(milliseconds: 200),
  pageBuilder: (context, _, _) => builder(context),
  transitionsBuilder: (context, animation, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: AppMotion.curve),
    child: child,
  ),
);

/// "‹ History" at the top of a pushed screen.
class BackLink extends StatelessWidget {
  const BackLink({super.key, required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Back to $label',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).maybePop(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: c.ink),
              const SizedBox(width: 4),
              Text(label, style: context.type.body.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
