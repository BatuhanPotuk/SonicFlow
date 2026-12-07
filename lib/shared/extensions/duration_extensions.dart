extension DurationClockFormat on Duration {
  /// Formats as `m:ss` (or `h:mm:ss` for long tracks), e.g. `3:42`.
  /// Returns `--:--` when duration metadata is unavailable (`<= 0`).
  String get toClock {
    if (inSeconds <= 0) return '--:--';
    return toElapsedClock;
  }

  /// Formats an active playback timestamp, rendering zero as `0:00`.
  String get toElapsedClock {
    final safe = isNegative ? Duration.zero : this;
    final hours = safe.inHours;
    final minutes = safe.inMinutes.remainder(60);
    final seconds = safe.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
    }
    return '$minutes:$seconds';
  }
}
