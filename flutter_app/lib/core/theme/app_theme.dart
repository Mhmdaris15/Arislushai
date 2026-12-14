import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Design tokens for the Soft-Aura + High-Contrast Bento system (see PLAN.md §2).
///
/// The app deliberately avoids Material widgets, so the theme is a plain
/// [InheritedWidget] instead of `ThemeData` + `ThemeExtension`.

/// 8pt spacing grid.
abstract final class AppSpace {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s16 = 16;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s48 = 48;

  /// Internal padding of a Bento card.
  static const double cardPadding = 20;
}

abstract final class AppRadius {
  static const double card = 28;
  static const double inner = 20;
  static const double pill = 999;
}

abstract final class AppMotion {
  static const Duration tap = Duration(milliseconds: 120);
  static const Duration standard = Duration(milliseconds: 240);
  static const Curve curve = Curves.easeOutCubic;

  /// Zero when the platform asks for reduced motion.
  static Duration of(BuildContext context, [Duration d = standard]) =>
      MediaQuery.maybeDisableAnimationsOf(context) == true ? Duration.zero : d;
}

@immutable
class AppColors {
  const AppColors({
    required this.brightness,
    required this.canvas,
    required this.auraLavender,
    required this.auraPeach,
    required this.auraMint,
    required this.surface,
    required this.glass,
    required this.glassBorder,
    required this.inset,
    required this.obsidian,
    required this.obsidianRaised,
    required this.onObsidian,
    required this.onObsidianMuted,
    required this.ink,
    required this.inkMuted,
    required this.inkTranslation,
    required this.inkTentative,
    required this.accent,
    required this.onAccent,
    required this.hairline,
    required this.recording,
    required this.offlineReady,
  });

  final Brightness brightness;
  final Color canvas;
  final Color auraLavender;
  final Color auraPeach;
  final Color auraMint;
  final Color surface;
  final Color glass;
  final Color glassBorder;
  final Color inset;
  final Color obsidian;
  final Color obsidianRaised;
  final Color onObsidian;
  final Color onObsidianMuted;
  final Color ink;
  final Color inkMuted;
  final Color inkTranslation;
  final Color inkTentative;
  final Color accent;

  /// Text and icons placed on [accent] (dark in both modes).
  final Color onAccent;
  final Color hairline;
  final Color recording;
  final Color offlineReady;

  static const light = AppColors(
    brightness: Brightness.light,
    canvas: Color(0xFFF7F7F9),
    auraLavender: Color(0xFFE6DEFA),
    auraPeach: Color(0xFFFDE6D8),
    auraMint: Color(0xFFEDF5E8),
    surface: Color(0xFFFFFFFF),
    glass: Color(0xD1FFFFFF), // rgba(255,255,255,0.82)
    glassBorder: Color(0x99FFFFFF),
    inset: Color(0xFFF2F2F5),
    obsidian: Color(0xFF141416),
    obsidianRaised: Color(0xFF1E1E22),
    onObsidian: Color(0xFFFFFFFF),
    onObsidianMuted: Color(0xFFA1A1AA),
    ink: Color(0xFF141416),
    inkMuted: Color(0xFF6E6E77),
    inkTranslation: Color(0xFF52525B),
    // Darker than the plan's #8E8E98 (3.24:1 on white) so tentative captions pass AA (4.5:1).
    inkTentative: Color(0xFF73737D),
    accent: Color(0xFFF4F3B8),
    onAccent: Color(0xFF141416),
    hairline: Color(0x14141416),
    recording: Color(0xFFFF4D4D),
    offlineReady: Color(0xFF22C55E),
  );

  /// Dark mode: near-black canvas with deep, low-key aura; raised graphite cards.
  static const dark = AppColors(
    brightness: Brightness.dark,
    canvas: Color(0xFF0B0B0E),
    auraLavender: Color(0xFF2B2450),
    auraPeach: Color(0xFF3A2A2C),
    auraMint: Color(0xFF1D3027),
    surface: Color(0xFF18181C),
    glass: Color(0xB8222228), // rgba(34,34,40,0.72)
    glassBorder: Color(0x1FFFFFFF),
    inset: Color(0xFF222228),
    obsidian: Color(0xFF2A2A31),
    obsidianRaised: Color(0xFF34343C),
    onObsidian: Color(0xFFFFFFFF),
    onObsidianMuted: Color(0xFFA9A9B3),
    ink: Color(0xFFF4F4F5),
    inkMuted: Color(0xFFA1A1AA),
    inkTranslation: Color(0xFFC4C4CC),
    inkTentative: Color(0xFF9A9AA6),
    accent: Color(0xFFF4F3B8),
    onAccent: Color(0xFF141416),
    hairline: Color(0x1AFFFFFF),
    recording: Color(0xFFFF5C5C),
    offlineReady: Color(0xFF34D07A),
  );
}

/// Text styles. Latin text uses Plus Jakarta Sans, which has **no Cyrillic
/// glyphs**, so every style falls back to Manrope for Russian. Both are bundled
/// (the app is offline-first). Numbers that change use JetBrains Mono with
/// tabular figures so they never jitter.
@immutable
class AppTypography {
  const AppTypography._({
    required this.heroLight,
    required this.heroBold,
    required this.title,
    required this.body,
    required this.bodyMuted,
    required this.caption,
    required this.captionTentative,
    required this.translation,
    required this.translationTentative,
    required this.chip,
    required this.label,
    required this.metricLarge,
    required this.metric,
    required this.metricSmall,
  });

  static const String _sans = 'PlusJakartaSans';
  static const String _mono = 'JetBrainsMono';
  static const List<String> _cyrillicFallback = ['Manrope'];

  static TextStyle _style({
    String family = _sans,
    required double size,
    required FontWeight weight,
    required Color color,
    double height = 1.3,
    double letterSpacing = 0,
    FontStyle fontStyle = FontStyle.normal,
    List<FontFeature>? features,
  }) {
    return TextStyle(
      fontFamily: family,
      fontFamilyFallback: _cyrillicFallback,
      fontSize: size,
      fontWeight: weight,
      // The bundled fonts are variable; set the wght axis explicitly.
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      fontStyle: fontStyle,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
      fontFeatures: features,
      decoration: TextDecoration.none,
    );
  }

  static const _tabular = [FontFeature.tabularFigures()];

  factory AppTypography.fromColors(AppColors c) {
    return AppTypography._(
      heroLight: _style(size: 28, weight: FontWeight.w300, color: c.ink, height: 1.15, letterSpacing: -0.4),
      heroBold: _style(size: 28, weight: FontWeight.w700, color: c.ink, height: 1.15, letterSpacing: -0.6),
      title: _style(size: 18, weight: FontWeight.w700, color: c.ink, height: 1.25, letterSpacing: -0.2),
      body: _style(size: 15, weight: FontWeight.w500, color: c.ink, height: 1.4),
      bodyMuted: _style(size: 14, weight: FontWeight.w400, color: c.inkMuted, height: 1.4),
      caption: _style(size: 18, weight: FontWeight.w600, color: c.ink, height: 1.38),
      captionTentative: _style(
        size: 18,
        weight: FontWeight.w600,
        color: c.inkTentative,
        height: 1.38,
        fontStyle: FontStyle.italic,
      ),
      translation: _style(size: 15, weight: FontWeight.w400, color: c.inkTranslation, height: 1.42),
      translationTentative: _style(
        size: 15,
        weight: FontWeight.w400,
        color: c.inkTentative,
        height: 1.42,
        fontStyle: FontStyle.italic,
      ),
      chip: _style(size: 14, weight: FontWeight.w600, color: c.ink, height: 1.2),
      label: _style(size: 12, weight: FontWeight.w600, color: c.inkMuted, height: 1.2, letterSpacing: 0.2),
      metricLarge: _style(
        family: _mono,
        size: 40,
        weight: FontWeight.w500,
        color: c.ink,
        height: 1.1,
        letterSpacing: -1,
        features: _tabular,
      ),
      metric: _style(
        family: _mono,
        size: 28,
        weight: FontWeight.w500,
        color: c.ink,
        height: 1.1,
        letterSpacing: -0.6,
        features: _tabular,
      ),
      metricSmall: _style(
        family: _mono,
        size: 13,
        weight: FontWeight.w500,
        color: c.inkMuted,
        height: 1.2,
        features: _tabular,
      ),
    );
  }

  static final AppTypography standard = AppTypography.fromColors(AppColors.light);
  static final AppTypography standardDark = AppTypography.fromColors(AppColors.dark);

  final TextStyle heroLight;
  final TextStyle heroBold;
  final TextStyle title;
  final TextStyle body;
  final TextStyle bodyMuted;

  /// Final Russian caption (primary reading text).
  final TextStyle caption;
  final TextStyle captionTentative;

  /// Final translation (EN / ID).
  final TextStyle translation;
  final TextStyle translationTentative;
  final TextStyle chip;
  final TextStyle label;

  /// Timers, latency and memory readouts (tabular figures).
  final TextStyle metricLarge;
  final TextStyle metric;
  final TextStyle metricSmall;
}

class AppTheme extends InheritedWidget {
  const AppTheme({
    super.key,
    this.colors = AppColors.light,
    required this.typography,
    required super.child,
  });

  /// The light or dark palette with its matching type styles.
  factory AppTheme.standard({Key? key, Brightness brightness = Brightness.light, required Widget child}) {
    final dark = brightness == Brightness.dark;
    return AppTheme(
      key: key,
      colors: dark ? AppColors.dark : AppColors.light,
      typography: dark ? AppTypography.standardDark : AppTypography.standard,
      child: child,
    );
  }

  final AppColors colors;
  final AppTypography typography;

  static AppTheme of(BuildContext context) {
    final t = context.dependOnInheritedWidgetOfExactType<AppTheme>();
    assert(t != null, 'No AppTheme found. Wrap the app in AppTheme.');
    return t!;
  }

  @override
  bool updateShouldNotify(AppTheme old) => colors != old.colors || typography != old.typography;
}

extension AppThemeContext on BuildContext {
  AppColors get colors => AppTheme.of(this).colors;
  AppTypography get type => AppTheme.of(this).typography;
}

/// Contrast ratio (WCAG 2.x) of [fg] over an opaque [bg].
double contrastRatio(Color fg, Color bg) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final a = lum(fg), b = lum(bg);
  final hi = a > b ? a : b, lo = a > b ? b : a;
  return (hi + 0.05) / (lo + 0.05);
}
