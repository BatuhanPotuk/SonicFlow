import 'package:flutter/material.dart';

/// Centralized color tokens for SonicFlow's Black + Dark Gray + Electric Blue
/// dark-first design system.
///
/// Structured in two clear tiers (Core Brand/Surface Palette -> Semantic Tokens)
/// so feature screens never rely on raw hex values or ad-hoc gradients.
abstract final class AppColors {
  // ---------------------------------------------------------------------------
  // Core Brand & Base Palette
  // ---------------------------------------------------------------------------

  /// Primary pure dark canvas used for Scaffold backgrounds.
  static const Color background = Color(0xFF090909);

  /// Primary elevated dark gray surface used for cards, bottom nav, inputs.
  static const Color surface = Color(0xFF181818);

  /// Secondary elevated surface for active rows, sheets, chips, and badges.
  static const Color surfaceElevated = Color(0xFF202020);

  /// Highest subtle neutral layer for pressed states and hover fills.
  static const Color surfaceHighlight = Color(0xFF2A2A2A);

  /// Slightly deeper neutral surface for AIMP-style side drawer separation.
  static const Color drawerSurface = Color(0xFF121212);

  /// Primary brand accent (SonicFlow Electric Blue): active states, primary CTAs,
  /// active tab/drawer rail indicators, and player progress track.
  static const Color primary = Color(0xFF3B82F6);

  /// Lighter electric blue for high-contrast text accents & focus rings on dark bg.
  static const Color primaryLight = Color(0xFF60A5FA);

  /// Deeper electric blue for pressed states on primary filled controls.
  static const Color primaryDark = Color(0xFF2563EB);

  /// Subtle electric-blue tinted container for selected drawer items, chips, and badges.
  static const Color primaryContainer = Color(0xFF14213D);

  /// Secondary sky-blue accent harmonized with Electric Blue (zero purple).
  static const Color secondary = Color(0xFF38BDF8);

  /// Deeper sky blue for pressed states on secondary actions.
  static const Color secondaryDark = Color(0xFF0284C7);

  /// Subtle blue-tinted container for secondary badges and status pills.
  static const Color secondaryContainer = Color(0xFF0F2233);

  // ---------------------------------------------------------------------------
  // Text & Icon Hierarchy (WCAG AA/AAA verified against #090909 & #181818)
  // ---------------------------------------------------------------------------

  /// Primary foreground text & active icons (~18.4:1 on #090909, ~16.2:1 on #181818).
  static const Color textPrimary = Color(0xFFF4F4F5);

  /// Secondary body, metadata, artist names, inactive nav icons (~6.9:1 on #181818).
  static const Color textSecondary = Color(0xFFA1A1AA);

  /// Muted hints, disabled controls, and subtle metadata.
  static const Color textMuted = Color(0xFF71717A);

  /// Foreground rendered directly on top of [primary] (#3B82F6).
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// Foreground rendered directly on top of [secondary] (#38BDF8).
  static const Color onSecondary = Color(0xFF090909);

  // ---------------------------------------------------------------------------
  // Borders, Dividers & Overlays
  // ---------------------------------------------------------------------------

  /// Standard hairline border for inputs, cards, and active separation.
  static const Color border = Color(0xFF262626);

  /// Subtle separator for list rows and AIMP-style drawer sections.
  static const Color divider = Color(0xFF262626);

  /// Modal and drawer backdrop scrim that preserves dark foreground legibility.
  static const Color scrim = Color(0xB8000000);

  // ---------------------------------------------------------------------------
  // Semantic Status Colors
  // ---------------------------------------------------------------------------

  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFF87171);
  static const Color onError = Color(0xFF090909);
  static const Color info = Color(0xFF38BDF8);

  /// Subtle electric-blue tinted highlight for the currently loaded song row.
  static const Color activeTrackRow = Color(0x3D3B82F6);

  // ---------------------------------------------------------------------------
  // Artwork Framing & Default Fallback
  // ---------------------------------------------------------------------------

  /// Subtle hairline border around album covers so dark art never melts into dark surfaces.
  static const Color artworkBorder = Color(0x1AFFFFFF);

  /// Calm neutral dark gray surface for default cover art when a track has no artwork.
  static const Color artworkPlaceholderBg = Color(0xFF181818);

  /// Subtle inner disc ring on the default cover art.
  static const Color artworkPlaceholderRing = Color(0x18FFFFFF);

  /// Understated disc glyph color for the default cover art.
  static const Color artworkPlaceholderIcon = Color(0xFF71717A);

  // ---------------------------------------------------------------------------
  // Vinyl Disc, Visualizer, Seek Halo & Skeleton Tokens (SonicFlow Dark Palette)
  // ---------------------------------------------------------------------------

  /// Matte black vinyl record body.
  static const Color vinylSurface = Color(0xFF111111);

  /// Concentric vinyl record groove highlight.
  static const Color vinylGroove = Color(0x18FFFFFF);

  /// Subtle radial sheen across the matte vinyl surface.
  static const Color vinylSheen = Color(0x12FFFFFF);

  /// Understated tonearm shaft and pivot tones.
  static const Color vinylTonearm = Color(0xFFA1A1AA);
  static const Color vinylTonearmHead = Color(0xFF2A2A2A);

  /// Translucent electric-blue touch halo expanding around the active seek thumb.
  static const Color seekHalo = Color(0x3D3B82F6);

  /// Low-contrast dark skeleton shimmer stops matching surface elevation.
  static const Color skeletonBase = Color(0xFF181818);
  static const Color skeletonHighlight = Color(0xFF262626);

  /// Muted dark-neutral & blue-slate fallback accent tones (zero purple).
  static const List<Color> artworkPalette = [
    Color(0xFF1D4ED8), // deep electric blue
    Color(0xFF0369A1), // ocean blue
    Color(0xFF0F766E), // deep teal
    Color(0xFF334155), // cool slate
    Color(0xFF1E3A8A), // midnight blue
    Color(0xFF155E75), // petrol cyan
    Color(0xFF3F3F46), // charcoal zinc
    Color(0xFF1E40AF), // cobalt blue
  ];

  /// Returns a stable fallback accent color for the given [index].
  static Color artworkColor(int index) =>
      artworkPalette[index.abs() % artworkPalette.length];
}
