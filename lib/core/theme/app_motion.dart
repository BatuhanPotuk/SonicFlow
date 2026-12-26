import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

/// Shared motion tokens for SonicFlow, aligned with Emil Kowalski's standards:
/// strong ease-out for UI, iOS-style sheet curve for full-screen transitions,
/// sub-300ms UI durations, and asymmetric open/close timing.
abstract final class AppMotion {
  /// Strong ease-out curve for responsive UI transitions and button presses.
  static const Curve easeOut = Cubic(0.23, 1.0, 0.32, 1.0);

  /// Steep start, gentle settle curve for full-height sheets (Now Playing).
  static const Curve easeSheet = Cubic(0.32, 0.72, 0.0, 1.0);

  /// Tactile button/card press feedback (100–160ms budget).
  static const Duration pressFeedback = Duration(milliseconds: 120);

  /// Seekbar halo expansion and floating time preview fade.
  static const Duration seekHalo = Duration(milliseconds: 150);

  /// Play/pause icon swap and subtle state transitions (< 300ms budget).
  static const Duration stateChange = Duration(milliseconds: 180);

  /// Skeleton-to-content crossfade with zero layout shift.
  static const Duration skeletonFade = Duration(milliseconds: 220);

  /// Directional track slide + crossfade on swipe or next/previous.
  static const Duration trackSlide = Duration(milliseconds: 240);

  /// Now Playing cover playing/paused physical scale response (< 300ms budget).
  static const Duration artworkScale = Duration(milliseconds: 240);

  /// Drag snap-back duration fallback when reduced motion is off.
  static const Duration snapBack = Duration(milliseconds: 240);

  /// Rounded square cover <-> spinning vinyl record transition.
  static const Duration vinylMorph = Duration(milliseconds: 280);

  /// Tonearm pivot onto / off the spinning vinyl disc.
  static const Duration tonearmMove = Duration(milliseconds: 300);

  /// Subtle dynamic album-art background wash transition (300–500ms budget).
  static const Duration backgroundTransition = Duration(milliseconds: 400);

  /// Slow, calm turntable rotation period (14 seconds per full revolution).
  static const Duration vinylRotation = Duration(seconds: 14);

  /// Shimmer sweep cycle for skeleton loading placeholders.
  static const Duration skeletonShimmer = Duration(milliseconds: 1400);

  /// Asymmetric sheet open/close durations (exit is snappier than enter).
  static const Duration sheetEnter = Duration(milliseconds: 340);
  static const Duration sheetExit = Duration(milliseconds: 240);

  /// Snappy, critically-balanced spring for interruptible drag snap-back.
  static const SpringDescription dismissSpring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 30.0,
  );

  /// Slightly brisker spring for horizontal track swipe snap-back.
  static const SpringDescription swipeSpring = SpringDescription(
    mass: 1.0,
    stiffness: 420.0,
    damping: 32.0,
  );
}
