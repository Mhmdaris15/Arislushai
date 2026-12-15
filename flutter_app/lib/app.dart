import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/aura_scaffold.dart';
import 'core/theme/pill_chip.dart';
import 'core/theme/theme_mode.dart';
import 'features/gallery/design_gallery_screen.dart';
import 'features/lab/audio_lab_screen.dart';
import 'features/setup/setup_screen.dart';

/// Override the first route, e.g. `--dart-define=INITIAL_ROUTE=/design-gallery`.
const _initialRoute = String.fromEnvironment('INITIAL_ROUTE', defaultValue: '/');

class ArislushaiApp extends ConsumerWidget {
  const ArislushaiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return WidgetsApp(
      title: 'Арислушай',
      color: AppColors.light.canvas,
      debugShowCheckedModeBanner: false,
      initialRoute: _initialRoute,
      builder: (context, child) {
        final brightness = switch (mode) {
          AppThemeMode.light => Brightness.light,
          AppThemeMode.dark => Brightness.dark,
          AppThemeMode.system => MediaQuery.platformBrightnessOf(context),
        };
        final dark = brightness == Brightness.dark;
        return AppTheme.standard(
          brightness: brightness,
          // Transparent system bars; icons flip with the theme so they stay readable.
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: const Color(0x00000000),
              systemNavigationBarColor: const Color(0x00000000),
              systemNavigationBarContrastEnforced: false,
              statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
              systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            ),
            child: child!,
          ),
        );
      },
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (context, _, _) => builder(context),
        transitionsBuilder: (context, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          child: child,
        ),
      ),
      routes: {
        // First launch downloads the speech models before anything else opens.
        '/': (_) => const SetupGate(child: _PlaceholderHome()),
        DesignGalleryScreen.route: (_) => const DesignGalleryScreen(),
        AudioLabScreen.route: (_) => const AudioLabScreen(),
      },
    );
  }
}

/// Stand-in until the four tabs exist (Phase 3).
class _PlaceholderHome extends StatelessWidget {
  const _PlaceholderHome();

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return AuraScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('Арислушай', style: t.heroLight),
          Text('coming together', style: t.heroBold),
          const SizedBox(height: AppSpace.s24),
          Text('Preview: live Russian captions with translation, in the audio lab.', style: t.bodyMuted),
          const SizedBox(height: AppSpace.s16),
          // In release builds too: until the Live tab exists (Phase 3), the lab is how the preview is used.
          Align(
            alignment: Alignment.centerLeft,
            child: PillChip(
              label: 'Open audio lab',
              selected: true,
              onTap: () => Navigator.of(context).pushNamed(AudioLabScreen.route),
            ),
          ),
          // Debug only; the route stays reachable via INITIAL_ROUTE.
          if (kDebugMode) ...[
            const SizedBox(height: AppSpace.s8),
            Align(
              alignment: Alignment.centerLeft,
              child: PillChip(
                label: 'Open design gallery',
                selected: true,
                onTap: () => Navigator.of(context).pushNamed(DesignGalleryScreen.route),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
