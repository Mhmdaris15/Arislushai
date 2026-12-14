import 'package:flutter/widgets.dart';

/// A Phosphor glyph in both weights. Regular is for inactive states, Fill for active ones.
typedef IconPair = ({IconData regular, IconData fill});

/// Phosphor icons (MIT, https://phosphoricons.com) used by the app.
///
/// The fonts are bundled directly. The `phosphor_flutter` package 2.1.0 does not
/// compile on Flutter 3.50 (`IconData` became a final class), and only a handful
/// of glyphs are needed. Codepoints are identical in the Regular and Fill fonts.
/// Each `IconData` is a literal constant so unused glyphs can be tree-shaken.
abstract final class AppIcon {
  static const IconPair microphone = (
    regular: IconData(0xe326, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe326, fontFamily: 'PhosphorFill'),
  );
  static const IconPair history = ( // clock-counter-clockwise
    regular: IconData(0xe1a0, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe1a0, fontFamily: 'PhosphorFill'),
  );
  static const IconPair sparkle = (
    regular: IconData(0xe6a2, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe6a2, fontFamily: 'PhosphorFill'),
  );
  static const IconPair flask = (
    regular: IconData(0xe79e, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe79e, fontFamily: 'PhosphorFill'),
  );
  static const IconPair stop = (
    regular: IconData(0xe46c, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe46c, fontFamily: 'PhosphorFill'),
  );
  static const IconPair lightning = (
    regular: IconData(0xe2de, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe2de, fontFamily: 'PhosphorFill'),
  );
  static const IconPair timer = (
    regular: IconData(0xe492, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe492, fontFamily: 'PhosphorFill'),
  );
  static const IconPair memory = (
    regular: IconData(0xe9c4, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe9c4, fontFamily: 'PhosphorFill'),
  );
  static const IconPair stack = (
    regular: IconData(0xe466, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe466, fontFamily: 'PhosphorFill'),
  );
  static const IconPair caretRight = (
    regular: IconData(0xe13a, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe13a, fontFamily: 'PhosphorFill'),
  );
}
