import 'package:flutter/material.dart';

/// Consistent spacing, radius, icon sizing, and component geometry tokens.
///
/// Built on a strict 4dp/8dp spatial rhythm and aligned with mobile touch
/// ergonomics (>= 48dp touch targets) plus Musicolet/AIMP layout proportions.
abstract final class AppDimensions {
  // ---------------------------------------------------------------------------
  // Spacing Scale (4dp / 8dp Rhythm)
  // ---------------------------------------------------------------------------

  static const double spacingXxs = 4.0;
  static const double spacingXs = 8.0;
  static const double spacingSm = 12.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 20.0;
  static const double spacingXl = 24.0;
  static const double spacingXxl = 32.0;
  static const double spacingSection = 40.0;

  // Common EdgeInsets Presets
  static const EdgeInsets screenPadding = EdgeInsets.symmetric(
    horizontal: spacingMd,
    vertical: spacingSm,
  );
  static const EdgeInsets cardPadding = EdgeInsets.all(spacingSm);
  static const EdgeInsets listTilePadding = EdgeInsets.symmetric(
    horizontal: spacingMd,
    vertical: spacingXxs,
  );

  // ---------------------------------------------------------------------------
  // Corner Radius Scale
  // ---------------------------------------------------------------------------

  static const double radiusXs = 4.0;
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 24.0;
  static const double radiusFull = 999.0;

  static const BorderRadius borderRadiusSm = BorderRadius.all(
    Radius.circular(radiusSm),
  );
  static const BorderRadius borderRadiusMd = BorderRadius.all(
    Radius.circular(radiusMd),
  );
  static const BorderRadius borderRadiusLg = BorderRadius.all(
    Radius.circular(radiusLg),
  );
  static const BorderRadius borderRadiusFull = BorderRadius.all(
    Radius.circular(radiusFull),
  );

  // ---------------------------------------------------------------------------
  // Borders & Dividers
  // ---------------------------------------------------------------------------

  static const double borderWidth = 1.0;
  static const double borderWidthFocused = 1.5;
  static const double dividerThickness = 1.0;

  // ---------------------------------------------------------------------------
  // Icon & Touch Target Tokens
  // ---------------------------------------------------------------------------

  static const double iconXs = 16.0;
  static const double iconSm = 20.0;
  static const double iconMd = 24.0;
  static const double iconLg = 28.0;
  static const double iconXl = 36.0;

  /// Minimum interactive tap target per Android/Material accessibility rules.
  static const double minTouchTarget = 48.0;

  // ---------------------------------------------------------------------------
  // Structural Component Tokens (Musicolet + AIMP Inspired)
  // ---------------------------------------------------------------------------

  static const double appBarHeight = 56.0;
  static const double bottomNavHeight = 64.0;
  static const double bottomNavIndicatorHeight = 2.5;

  /// Categorized side drawer geometry (AIMP-inspired).
  static const double drawerWidth = 296.0;
  static const double drawerActiveIndicatorWidth = 3.5;
  static const double drawerSubItemIndent = 44.0;

  /// Library album grid & track row geometry (Musicolet/AIMP-inspired).
  static const int albumGridCrossAxisCount = 3;
  static const double albumGridSpacing = 10.0;
  static const double albumCardRadius = 10.0;
  static const double trackRowArtworkSize = 50.0;
  static const double trackRowMinHeight = 64.0;

  /// Home screen geometry.
  static const double homeMaxContentWidth = 760.0;
  static const double sectionHeaderMinHeight = 36.0;
  static const double recentlyPlayedItemWidth = 132.0;
  static const double quickAccessBadgeSize = 34.0;
  static const double quickAccessThumbSize = 34.0;
  static const double logoSizeSm = 28.0;
  static const double logoSizeMd = 44.0;
  static const double placeholderIconContainer = 72.0;
  static const double nowPlayingArtworkMaxWidth = 320.0;
  static const double nowPlayingCoverRadius = 20.0;

  /// Drawer item geometry.
  static const double drawerItemHeight = 48.0;
  static const double drawerIndicatorHeight = 20.0;

  /// Player & mini-player geometry.
  static const double miniPlayerHeight = 64.0;
  static const double miniPlayerArtworkSize = 44.0;
  static const double miniPlayerPlayButtonSize = 40.0;
  static const double miniPlayerProgressHeight = 2.5;
  static const double sliderTrackHeight = 4.0;
  static const double sliderThumbRadius = 6.5;

  /// Button & input geometry.
  static const double buttonMinHeight = 48.0;
  static const double inputMinHeight = 48.0;
}
