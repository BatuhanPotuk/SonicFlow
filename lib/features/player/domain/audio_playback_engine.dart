import 'playback_state.dart';

/// Platform-neutral contract for the single centralized audio playback engine.
///
/// Production uses `just_audio` + `audio_service`; unit and widget tests inject
/// a deterministic fake engine without touching native audio channels.
abstract interface class AudioPlaybackEngine {
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<bool> get playingStream;

  /// Emits an event whenever the currently loaded track finishes playing.
  Stream<void> get completedStream;

  /// Emits when Next is triggered externally (notification panel / headset).
  Stream<void> get skipToNextStream;

  /// Emits when Previous is triggered externally (notification panel / headset).
  Stream<void> get skipToPreviousStream;

  /// Emits when Stop is triggered externally from the notification panel.
  Stream<void> get externalStopStream;

  /// Syncs transport capabilities and repeat/shuffle mode to external media surfaces.
  void updateTransportCapabilities({
    required bool canSkipPrevious,
    required bool canSkipNext,
    bool isShuffleEnabled = false,
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
  });

  /// Applies [mode] to the underlying audio engine (e.g. `just_audio` `LoopMode.one`
  /// for gapless single-track repeat) without introducing a parallel player.
  Future<void> setRepeatMode(PlaybackRepeatMode mode);

  /// Loads a local audio file at [filePath] and returns its decoded duration.
  ///
  /// Optional track metadata ([trackId], [title], [artist], [album], [duration],
  /// [coverPath], [coverAsset]) is forwarded to the active background media
  /// service for notification and lock-screen surfaces.
  Future<Duration?> loadFile(
    String filePath, {
    String? trackId,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    String? coverPath,
    String? coverAsset,
  });

  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> dispose();
}
