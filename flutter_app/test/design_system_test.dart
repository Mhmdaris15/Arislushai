import 'dart:io';

import 'package:arislushai/core/theme/app_theme.dart';
import 'package:arislushai/core/theme/aura_scaffold.dart';
import 'package:arislushai/core/theme/bento_card.dart';
import 'package:arislushai/core/theme/floating_nav_bar.dart';
import 'package:arislushai/core/theme/pill_chip.dart';
import 'package:arislushai/core/theme/theme_mode.dart';
import 'package:arislushai/features/gallery/design_gallery_screen.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

Widget _host(Widget child, {Brightness brightness = Brightness.light}) => ProviderScope(
  overrides: [sharedPreferencesProvider.overrideWithValue(_prefs)],
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(390, 844), disableAnimations: true),
      child: AppTheme.standard(brightness: brightness, child: child),
    ),
  ),
);

Future<void> _loadFont(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

void main() {
  // Real font metrics, not the test font where every glyph is a full square.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
    await _loadFont('PlusJakartaSans', 'assets/fonts/PlusJakartaSans.ttf');
    await _loadFont('Manrope', 'assets/fonts/Manrope.ttf');
    await _loadFont('JetBrainsMono', 'assets/fonts/JetBrainsMono.ttf');
    await _loadFont('PhosphorRegular', 'assets/fonts/Phosphor-Regular.ttf');
    await _loadFont('PhosphorFill', 'assets/fonts/Phosphor-Fill.ttf');
  });

  group('contrast (WCAG 2.x)', () {
    test('known reference values', () {
      expect(contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)), closeTo(21, 0.01));
      expect(contrastRatio(const Color(0xFFFFFFFF), const Color(0xFFFFFFFF)), closeTo(1, 0.001));
    });

    for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
      group(name, () {
        test('every text token reaches AA (4.5:1) on cards and on the canvas', () {
          for (final bg in [c.surface, c.canvas, c.inset]) {
            expect(contrastRatio(c.ink, bg), greaterThanOrEqualTo(4.5), reason: 'ink on $bg');
            expect(contrastRatio(c.inkMuted, bg), greaterThanOrEqualTo(4.5), reason: 'muted on $bg');
            expect(contrastRatio(c.inkTranslation, bg), greaterThanOrEqualTo(4.5), reason: 'translation on $bg');
          }
          // Tentative captions only ever sit on cards.
          expect(contrastRatio(c.inkTentative, c.surface), greaterThanOrEqualTo(4.5), reason: 'tentative');
        });

        test('text on the hero surface reaches AA', () {
          expect(contrastRatio(c.onObsidian, c.obsidian), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(c.onObsidianMuted, c.obsidian), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(c.accent, c.obsidian), greaterThanOrEqualTo(4.5));
        });

        test('dark ink on the accent pill reaches AA', () {
          expect(contrastRatio(c.onAccent, c.accent), greaterThanOrEqualTo(4.5));
        });

        test('the recording dot is visible (3:1) against the hero surface', () {
          expect(contrastRatio(c.recording, c.obsidian), greaterThanOrEqualTo(3.0));
        });
      });
    }
  });

  group('typography', () {
    test('every style falls back to a Cyrillic-capable font', () {
      final t = AppTypography.standard;
      for (final s in [t.heroLight, t.heroBold, t.caption, t.captionTentative, t.translation, t.metric]) {
        expect(s.fontFamilyFallback, contains('Manrope'));
      }
    });

    test('numeric styles use tabular figures', () {
      final t = AppTypography.standard;
      for (final s in [t.metricLarge, t.metric, t.metricSmall]) {
        expect(s.fontFeatures, contains(const FontFeature.tabularFigures()));
      }
    });

    test('hero lines differ only by weight and spacing as specified', () {
      final t = AppTypography.standard;
      expect(t.heroLight.fontWeight, FontWeight.w300);
      expect(t.heroBold.fontWeight, FontWeight.w700);
      expect(t.heroLight.letterSpacing, -0.4);
      expect(t.heroBold.letterSpacing, -0.6);
      expect(t.caption.fontSize, 18);
      expect(t.caption.height, 1.38);
      expect(t.translation.fontSize, 15);
      expect(t.translation.height, 1.42);
    });
  });

  group('widgets', () {
    testWidgets('PillChip reports taps and keeps a 44 px touch target', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          Center(
            child: PillChip(label: 'EN', onTap: () => taps++),
          ),
        ),
      );
      await tester.tap(find.text('EN'));
      expect(taps, 1);
      expect(tester.getSize(find.byType(PillChip)).height, greaterThanOrEqualTo(44));
    });

    testWidgets('FloatingNavBar emits the tapped index', (tester) async {
      int? picked;
      await tester.pumpWidget(_host(Center(child: FloatingNavBar(currentIndex: 0, onChanged: (i) => picked = i))));
      await tester.tap(find.bySemanticsLabel('Settings'));
      expect(picked, 2);
    });

    testWidgets('BentoCard with onTap is a button', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          Center(
            child: BentoCard(onTap: () => taps++, child: const Text('x')),
          ),
        ),
      );
      await tester.tap(find.text('x'));
      expect(taps, 1);
    });

    testWidgets('AuraScaffold shows body and floating bar', (tester) async {
      await tester.pumpWidget(_host(const AuraScaffold(body: Text('body'), floatingBar: Text('bar'))));
      expect(find.text('body'), findsOneWidget);
      expect(find.text('bar'), findsOneWidget);
    });

    testWidgets('design gallery builds without layout errors at phone width', (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(const DesignGalleryScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('listen?'), findsOneWidget);
    });

    testWidgets('golden: design gallery, phone viewport', (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      debugDisableShadows = false; // tests default to hard-edged shadows
      addTearDown(() => debugDisableShadows = true);
      await tester.pumpWidget(_host(const DesignGalleryScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(DesignGalleryScreen), matchesGoldenFile('goldens/gallery_viewport.png'));
    }, tags: 'golden');

    testWidgets('golden: design gallery, full page', (tester) async {
      tester.view.physicalSize = const Size(390, 1900) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      debugDisableShadows = false; // tests default to hard-edged shadows
      addTearDown(() => debugDisableShadows = true);
      await tester.pumpWidget(_host(const DesignGalleryScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(DesignGalleryScreen), matchesGoldenFile('goldens/gallery_full.png'));
    }, tags: 'golden');
    testWidgets('golden: design gallery, dark, full page', (tester) async {
      tester.view.physicalSize = const Size(390, 1900) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      await tester.pumpWidget(_host(const DesignGalleryScreen(), brightness: Brightness.dark));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await expectLater(find.byType(DesignGalleryScreen), matchesGoldenFile('goldens/gallery_dark_full.png'));
    }, tags: 'golden');

    testWidgets('FloatingNavBar and chips build in dark mode', (tester) async {
      await tester.pumpWidget(
        _host(
          Center(
            child: Column(
              children: [
                PillChip(label: 'EN', selected: true, onTap: () {}),
                FloatingNavBar(currentIndex: 1, onChanged: (_) {}),
              ],
            ),
          ),
          brightness: Brightness.dark,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('theme mode', () {
    test('defaults to system, and a saved choice survives a restart', () async {
      SharedPreferences.setMockInitialValues({});
      var prefs = await SharedPreferences.getInstance();
      var container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
      expect(container.read(themeModeProvider), AppThemeMode.system);
      await container.read(themeModeProvider.notifier).set(AppThemeMode.dark);
      container.dispose();

      // "Restart": a fresh container over the same stored preferences.
      prefs = await SharedPreferences.getInstance();
      container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
      expect(container.read(themeModeProvider), AppThemeMode.dark);
      container.dispose();
    });
  });
}
