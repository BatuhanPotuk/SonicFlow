/// Platform-neutral contract for the single centralized audio playback engine.
///
/// Production uses `just_audio`; unit and widget tests inject a deterministic
/// fake engine without touching native audio channels.
abstract interface class AudioPlaybackEngine {
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<bool> get playingStream;

  /// Emits an event whenever the currently loaded track finishes playing.
  Stream<void> get completedStream;

  /// Loads a local audio file at [filePath] and returns its decoded duration.
  Future<Duration?> loadFile(String filePath);

  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> dispose();
}
