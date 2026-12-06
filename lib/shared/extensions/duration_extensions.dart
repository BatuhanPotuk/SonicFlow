extension DurationClockFormat on Duration {
  /// Formats as `m:ss` (or `h:mm:ss` for long tracks), e.g. `3:42`.
  /// Returns `--:--` when duration metadata is unavailable (`<= 0`).
  String get toClock {
    if (inSeconds <= 0) return '--:--';
    final hours = inHours;
    final minutes = inMinutes.remainder(60);
    final seconds = inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
    }
    return '$minutes:$seconds';
  }
}
