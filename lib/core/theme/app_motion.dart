import 'package:flutter/animation.dart';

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

  /// Play/pause icon swap and subtle track text crossfade (< 300ms budget).
  static const Duration stateChange = Duration(milliseconds: 180);

  /// Now Playing cover playing/paused physical scale response (< 300ms budget).
  static const Duration artworkScale = Duration(milliseconds: 240);

  /// Drag snap-back when a swipe-down dismiss is cancelled.
  static const Duration snapBack = Duration(milliseconds: 240);

  /// Asymmetric sheet open/close durations (exit is snappier than enter).
  static const Duration sheetEnter = Duration(milliseconds: 340);
  static const Duration sheetExit = Duration(milliseconds: 240);
}
