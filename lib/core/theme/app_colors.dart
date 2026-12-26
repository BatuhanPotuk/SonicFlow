import 'package:flutter/material.dart';

/// Centralized color tokens for SonicFlow's dark-first design system.
///
/// Structured in two clear tiers (Core Brand/Surface Palette -> Semantic Tokens)
/// so feature screens never rely on raw hex values or ad-hoc gradients.
abstract final class AppColors {
  // ---------------------------------------------------------------------------
  // Core Brand & Base Palette
  // ---------------------------------------------------------------------------

  /// Primary deep dark canvas used for Scaffold backgrounds.
  static const Color background = Color(0xFF101116);

  /// Primary elevated surface used for cards, bottom navigation, drawer, inputs.
  static const Color surface = Color(0xFF1C1E27);

  /// Secondary elevated surface for active rows, sheets, chips, and badges.
  static const Color surfaceElevated = Color(0xFF242733);

  /// Highest subtle neutral layer for pressed states and hover fills.
  static const Color surfaceHighlight = Color(0xFF2C3040);

  /// Slightly deeper surface variant for AIMP-style side drawer separation.
  static const Color drawerSurface = Color(0xFF151720);

  /// Primary brand accent (SonicFlow Violet): active states, primary CTAs,
  /// active tab/drawer rail indicators, and player progress track.
  static const Color primary = Color(0xFF8B5CF6);

  /// Lighter violet for high-contrast text accents and focus rings on dark bg.
  static const Color primaryLight = Color(0xFFA78BFA);

  /// Deeper violet for pressed states on primary filled controls.
  static const Color primaryDark = Color(0xFF7C3AED);

  /// Subtle violet-tinted container for selected drawer items, chips, and cards.
  static const Color primaryContainer = Color(0xFF261E3F);

  /// Secondary brand accent (SonicFlow Turquoise): favorites, queue/count badges,
  /// equalizer highlights, and secondary toggles.
  static const Color secondary = Color(0xFF22D3A6);

  /// Deeper turquoise for pressed states on secondary actions.
  static const Color secondaryDark = Color(0xFF14B890);

  /// Subtle turquoise-tinted container for secondary badges and status pills.
  static const Color secondaryContainer = Color(0xFF152E2B);

  // ---------------------------------------------------------------------------
  // Text & Icon Hierarchy (WCAG AA/AAA verified against #101116 & #1C1E27)
  // ---------------------------------------------------------------------------

  /// Primary foreground text & active icons (~17.2:1 on background).
  static const Color textPrimary = Color(0xFFF4F4F5);

  /// Secondary body, metadata, artist names, inactive nav icons (~6.3:1 on bg).
  static const Color textSecondary = Color(0xFF9295A3);

  /// Muted hints, disabled controls, and subtle metadata.
  static const Color textMuted = Color(0xFF6E7282);

  /// Foreground rendered directly on top of [primary] (#8B5CF6).
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// Foreground rendered directly on top of [secondary] (#22D3A6) (~10.2:1 AAA).
  static const Color onSecondary = Color(0xFF101116);

  // ---------------------------------------------------------------------------
  // Borders, Dividers & Overlays
  // ---------------------------------------------------------------------------

  /// Standard hairline border for inputs, cards, and active separation.
  static const Color border = Color(0xFF2A2D3B);

  /// Subtle separator for list rows and AIMP-style drawer sections.
  static const Color divider = Color(0xFF212430);

  /// Modal and drawer backdrop scrim that preserves dark foreground legibility.
  static const Color scrim = Color(0xB308090D);

  // ---------------------------------------------------------------------------
  // Semantic Status Colors
  // ---------------------------------------------------------------------------

  static const Color success = secondary;
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFF87171);
  static const Color onError = Color(0xFF101116);
  static const Color info = Color(0xFF38BDF8);

  /// Subtle violet-tinted highlight for the currently loaded song row.
  static const Color activeTrackRow = Color(0x52261E3F);

  // ---------------------------------------------------------------------------
  // Artwork Framing & Default Fallback
  // ---------------------------------------------------------------------------

  /// Subtle hairline border around album covers so dark art never melts into dark surfaces.
  static const Color artworkBorder = Color(0x18FFFFFF);

  /// Calm neutral surface for default cover art when a track has no artwork.
  static const Color artworkPlaceholderBg = Color(0xFF1E202B);

  /// Subtle inner disc ring on the default cover art.
  static const Color artworkPlaceholderRing = Color(0x16FFFFFF);

  /// Understated disc glyph color for the default cover art.
  static const Color artworkPlaceholderIcon = Color(0xFF6E7282);

  // ---------------------------------------------------------------------------
  // Vinyl Disc, Visualizer, Seek Halo & Skeleton Tokens (SonicFlow Dark Palette)
  // ---------------------------------------------------------------------------

  /// Matte black vinyl record body.
  static const Color vinylSurface = Color(0xFF14151B);

  /// Concentric vinyl record groove highlight.
  static const Color vinylGroove = Color(0x18FFFFFF);

  /// Subtle radial sheen across the matte vinyl surface.
  static const Color vinylSheen = Color(0x12FFFFFF);

  /// Understated tonearm shaft and pivot tones.
  static const Color vinylTonearm = Color(0xFF9295A3);
  static const Color vinylTonearmHead = Color(0xFF2C3040);

  /// Translucent violet touch halo expanding around the active seek thumb.
  static const Color seekHalo = Color(0x3D8B5CF6);

  /// Low-contrast dark skeleton shimmer stops matching surface elevation.
  static const Color skeletonBase = Color(0xFF1C1E27);
  static const Color skeletonHighlight = Color(0xFF262936);

  /// Muted fallback accent tones keyed by album index.
  static const List<Color> artworkPalette = [
    Color(0xFF4C3A8C), // deep violet
    Color(0xFF1F6F63), // teal
    Color(0xFF8A3B5C), // berry
    Color(0xFF2F4F86), // indigo
    Color(0xFF8A5A2B), // amber brown
    Color(0xFF3D6B3A), // moss green
    Color(0xFF6B3F8F), // plum
    Color(0xFF2E5E73), // petrol
  ];

  /// Returns a stable fallback accent color for the given [index].
  static Color artworkColor(int index) =>
      artworkPalette[index.abs() % artworkPalette.length];
}
