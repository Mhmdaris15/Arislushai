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
  static const IconPair history = (
    // clock-counter-clockwise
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
  static const IconPair gear = (
    regular: IconData(0xe272, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe272, fontFamily: 'PhosphorFill'),
  );
  static const IconPair copy = (
    regular: IconData(0xe1ca, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe1ca, fontFamily: 'PhosphorFill'),
  );
  static const IconPair share = (
    regular: IconData(0xe408, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe408, fontFamily: 'PhosphorFill'),
  );
  static const IconPair trash = (
    regular: IconData(0xe4a6, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe4a6, fontFamily: 'PhosphorFill'),
  );
  static const IconPair arrowDown = (
    regular: IconData(0xe03e, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe03e, fontFamily: 'PhosphorFill'),
  );
  static const IconPair caretLeft = (
    regular: IconData(0xe138, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe138, fontFamily: 'PhosphorFill'),
  );
  static const IconPair caretDown = (
    regular: IconData(0xe136, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe136, fontFamily: 'PhosphorFill'),
  );
  static const IconPair translate = (
    regular: IconData(0xe4a2, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe4a2, fontFamily: 'PhosphorFill'),
  );
  static const IconPair key = (
    regular: IconData(0xe2d6, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe2d6, fontFamily: 'PhosphorFill'),
  );
  static const IconPair checkCircle = (
    regular: IconData(0xe184, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe184, fontFamily: 'PhosphorFill'),
  );
  static const IconPair warning = (
    regular: IconData(0xe4e0, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe4e0, fontFamily: 'PhosphorFill'),
  );
  static const IconPair globe = (
    regular: IconData(0xe288, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe288, fontFamily: 'PhosphorFill'),
  );
  static const IconPair refresh = (
    regular: IconData(0xe036, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe036, fontFamily: 'PhosphorFill'),
  );
  static const IconPair close = (
    regular: IconData(0xe4f6, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe4f6, fontFamily: 'PhosphorFill'),
  );
  static const IconPair clock = (
    regular: IconData(0xe19a, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe19a, fontFamily: 'PhosphorFill'),
  );
  static const IconPair download = (
    regular: IconData(0xe20c, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe20c, fontFamily: 'PhosphorFill'),
  );
  static const IconPair shield = (
    regular: IconData(0xe40c, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe40c, fontFamily: 'PhosphorFill'),
  );
  static const IconPair eye = (
    regular: IconData(0xe220, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe220, fontFamily: 'PhosphorFill'),
  );
  static const IconPair eyeSlash = (
    regular: IconData(0xe224, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe224, fontFamily: 'PhosphorFill'),
  );
  static const IconPair external = (
    regular: IconData(0xe5de, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe5de, fontFamily: 'PhosphorFill'),
  );
  static const IconPair lightbulb = (
    regular: IconData(0xe2dc, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe2dc, fontFamily: 'PhosphorFill'),
  );
  static const IconPair clipboard = (
    regular: IconData(0xe198, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe198, fontFamily: 'PhosphorFill'),
  );
  static const IconPair list = (
    regular: IconData(0xe2f2, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe2f2, fontFamily: 'PhosphorFill'),
  );
  static const IconPair fileText = (
    regular: IconData(0xe23a, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe23a, fontFamily: 'PhosphorFill'),
  );
  static const IconPair user = (
    regular: IconData(0xe4c2, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe4c2, fontFamily: 'PhosphorFill'),
  );
  static const IconPair signOut = (
    regular: IconData(0xe42a, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe42a, fontFamily: 'PhosphorFill'),
  );
  static const IconPair chatText = (
    regular: IconData(0xe17a, fontFamily: 'PhosphorRegular'),
    fill: IconData(0xe17a, fontFamily: 'PhosphorFill'),
  );
}
