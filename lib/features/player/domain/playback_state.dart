import '../../library/domain/song.dart';

/// Repeat mode cycle for SonicFlow playback: Off -> All -> One -> Off.
enum PlaybackRepeatMode {
  off,
  all,
  one;

  /// Returns the next repeat mode in the standard Off -> All -> One -> Off cycle.
  PlaybackRepeatMode get next => switch (this) {
        PlaybackRepeatMode.off => PlaybackRepeatMode.all,
        PlaybackRepeatMode.all => PlaybackRepeatMode.one,
        PlaybackRepeatMode.one => PlaybackRepeatMode.off,
      };
}

/// Immutable snapshot of SonicFlow's active playback session.
class PlaybackState {
  const PlaybackState({
    this.queue = const [],
    this.currentIndex = -1,
    this.activePlaylistId,
    this.isPlaying = false,
    this.isLoading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isShuffleEnabled = false,
    this.repeatMode = PlaybackRepeatMode.off,
    this.errorMessage,
  });

  final List<Song> queue;
  final int currentIndex;

  /// Non-null when the active queue originated from a user playlist.
  final String? activePlaylistId;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;
  final bool isShuffleEnabled;
  final PlaybackRepeatMode repeatMode;
  final String? errorMessage;

  Song? get currentSong =>
      currentIndex >= 0 && currentIndex < queue.length
          ? queue[currentIndex]
          : null;

  bool get hasSong => currentSong != null;

  bool get hasPrevious =>
      queue.isNotEmpty &&
      currentIndex >= 0 &&
      (currentIndex > 0 ||
          (repeatMode == PlaybackRepeatMode.all && queue.length > 1));

  bool get hasNext =>
      queue.isNotEmpty &&
      currentIndex >= 0 &&
      (currentIndex < queue.length - 1 ||
          (repeatMode == PlaybackRepeatMode.all && queue.length > 1));

  /// Normalized playback progress in `[0.0, 1.0]`.
  double get progress {
    final totalMs = effectiveDuration.inMilliseconds;
    if (totalMs <= 0) return 0.0;
    return (position.inMilliseconds / totalMs).clamp(0.0, 1.0);
  }

  /// Prefers the audio engine's decoded duration, falling back to stored tag duration.
  Duration get effectiveDuration {
    if (duration > Duration.zero) return duration;
    return currentSong?.duration ?? Duration.zero;
  }

  PlaybackState copyWith({
    List<Song>? queue,
    int? currentIndex,
    String? activePlaylistId,
    bool clearActivePlaylist = false,
    bool? isPlaying,
    bool? isLoading,
    Duration? position,
    Duration? duration,
    bool? isShuffleEnabled,
    PlaybackRepeatMode? repeatMode,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlaybackState(
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      activePlaylistId: clearActivePlaylist
          ? null
          : (activePlaylistId ?? this.activePlaylistId),
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isShuffleEnabled: isShuffleEnabled ?? this.isShuffleEnabled,
      repeatMode: repeatMode ?? this.repeatMode,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
