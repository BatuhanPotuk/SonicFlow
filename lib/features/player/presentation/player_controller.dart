import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../library/domain/song.dart';
import '../data/just_audio_playback_engine.dart';
import '../domain/audio_playback_engine.dart';
import '../domain/playback_state.dart';

/// Centralized playback controller shared across Home, Library, Mini Player,
/// and Now Playing screens.
///
/// Owns a single [AudioPlaybackEngine], manages queue synchronization with the
/// library, auto-advances on track completion, and guards against missing or
/// corrupt MP3 files.
class PlayerController extends ChangeNotifier {
  PlayerController({
    AudioPlaybackEngine? engine,
    required this.fileExistsCheck,
  }) : _engine = engine ?? JustAudioPlaybackEngine() {
    _positionSub = _engine.positionStream.listen(_onPositionChanged);
    _durationSub = _engine.durationStream.listen(_onDurationChanged);
    _playingSub = _engine.playingStream.listen(_onPlayingChanged);
    _completedSub = _engine.completedStream.listen((_) => _onTrackCompleted());
    _skipNextSub = _engine.skipToNextStream.listen((_) {
      unawaited(skipToNext());
    });
    _skipPrevSub = _engine.skipToPreviousStream.listen((_) {
      unawaited(skipToPrevious());
    });
    _externalStopSub = _engine.externalStopStream.listen((_) {
      _onExternalStop();
    });
  }

  static const Duration _restartThreshold = Duration(seconds: 3);

  final AudioPlaybackEngine _engine;
  final Future<bool> Function(Song song) fileExistsCheck;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<void>? _completedSub;
  StreamSubscription<void>? _skipNextSub;
  StreamSubscription<void>? _skipPrevSub;
  StreamSubscription<void>? _externalStopSub;

  PlaybackState _state = const PlaybackState();
  bool _loadedInEngine = false;
  int _loadSequence = 0;
  int? _pendingIndex;
  bool _disposed = false;

  PlaybackState get state => _state;
  Song? get currentSong => _state.currentSong;
  bool get isPlaying => _state.isPlaying;
  bool get isLoading => _state.isLoading;
  Duration get position => _state.position;
  Duration get duration => _state.effectiveDuration;
  double get progress => _state.progress;
  bool get hasNext => _state.hasNext;
  bool get hasPrevious => _state.hasPrevious;
  String? get errorMessage => _state.errorMessage;

  /// Keeps the active queue aligned with the persisted library whenever songs
  /// are loaded, imported, or deleted.
  Future<void> syncWithLibrary(List<Song> songs) async {
    _pendingIndex = null;
    if (songs.isEmpty) {
      if (_loadedInEngine || _state.isPlaying) {
        await stop();
      }
      _updateState(const PlaybackState());
      return;
    }

    final current = _state.currentSong;
    if (current == null) {
      // Pre-select the newest song in the Mini Player without auto-playing.
      _loadedInEngine = false;
      _updateState(
        PlaybackState(
          queue: List.unmodifiable(songs),
          currentIndex: 0,
          duration: songs.first.duration,
        ),
      );
      return;
    }

    final newIndex = songs.indexWhere((song) => song.id == current.id);
    if (newIndex == -1) {
      // Currently selected/playing track was removed from library.
      if (_loadedInEngine || _state.isPlaying) {
        try {
          await _engine.stop();
        } catch (_) {}
      }
      _loadedInEngine = false;
      _updateState(
        PlaybackState(
          queue: List.unmodifiable(songs),
          currentIndex: 0,
          duration: songs.first.duration,
        ),
      );
      return;
    }

    _updateState(
      _state.copyWith(
        queue: List.unmodifiable(songs),
        currentIndex: newIndex,
      ),
    );
  }

  /// Loads and starts playing [song], optionally updating the active [queue].
  Future<bool> playSong(Song song, {List<Song>? queue}) async {
    final activeQueue = queue != null && queue.isNotEmpty
        ? List<Song>.unmodifiable(queue)
        : (_state.queue.any((item) => item.id == song.id)
            ? _state.queue
            : List<Song>.unmodifiable([song]));
    final index = activeQueue.indexWhere((item) => item.id == song.id);
    if (index == -1) return false;

    return _loadAndPlayAtIndex(activeQueue, index, autoPlay: true);
  }

  /// Toggles between playing and paused; loads the selected song if needed.
  Future<void> togglePlayPause() async {
    if (_state.isLoading) return;
    final song = _state.currentSong;
    if (song == null) {
      _setError('Oynatılacak şarkı bulunamadı. Önce MP3 dosyası ekleyin.');
      return;
    }

    if (_state.isPlaying) {
      await pause();
      return;
    }

    if (!_loadedInEngine) {
      await _loadAndPlayAtIndex(_state.queue, _state.currentIndex,
          autoPlay: true);
      return;
    }

    // If track finished at the end, restart from 0:00 on play.
    final total = _state.effectiveDuration;
    if (total > Duration.zero && _state.position >= total) {
      await seek(Duration.zero);
    }

    await resume();
  }

  Future<void> resume() async {
    if (!_loadedInEngine) {
      await togglePlayPause();
      return;
    }
    try {
      _updateState(_state.copyWith(clearError: true));
      await _engine.play();
    } on AppException catch (error) {
      _setError(error.message);
    } catch (_) {
      _setError('Müzik devam ettirilemedi.');
    }
  }

  Future<void> pause() async {
    try {
      await _engine.pause();
    } on AppException catch (error) {
      _setError(error.message);
    } catch (_) {
      _setError('Müzik duraklatılamadı.');
    }
  }

  /// Stops playback and resets the position to the beginning of the current track.
  Future<void> stop() async {
    try {
      if (_loadedInEngine) {
        await _engine.stop();
        await _engine.seek(Duration.zero);
      }
      _pendingIndex = null;
      _loadedInEngine = false;
      _updateState(
        _state.copyWith(
          isPlaying: false,
          isLoading: false,
          position: Duration.zero,
          clearError: true,
        ),
      );
    } on AppException catch (error) {
      _setError(error.message);
    } catch (_) {
      _setError('Oynatma durdurulamadı.');
    }
  }

  /// Advances to the next song in the queue, if available.
  ///
  /// Uses [_pendingIndex] so rapid consecutive Next presses from the lock
  /// screen or notification advance predictably without losing taps.
  Future<void> skipToNext() async {
    final baseIndex = _pendingIndex ?? _state.currentIndex;
    if (baseIndex < 0 || baseIndex >= _state.queue.length - 1) return;
    await _loadAndPlayAtIndex(
      _state.queue,
      baseIndex + 1,
      autoPlay: true,
    );
  }

  /// Restarts the current track if past 3 seconds, otherwise skips to previous.
  Future<void> skipToPrevious() async {
    if (!_state.hasSong) return;

    if (_pendingIndex == null &&
        _loadedInEngine &&
        _state.position > _restartThreshold) {
      await seek(Duration.zero);
      return;
    }

    final baseIndex = _pendingIndex ?? _state.currentIndex;
    if (baseIndex <= 0) {
      if (_loadedInEngine) {
        await seek(Duration.zero);
      }
      return;
    }

    await _loadAndPlayAtIndex(
      _state.queue,
      baseIndex - 1,
      autoPlay: true,
    );
  }

  /// Seeks to [target] within the current song.
  Future<void> seek(Duration target) async {
    if (!_state.hasSong) return;

    final maxDuration = _state.effectiveDuration;
    final clamped = _clampDuration(target, maxDuration);

    if (!_loadedInEngine) {
      final loaded = await _loadAndPlayAtIndex(
        _state.queue,
        _state.currentIndex,
        autoPlay: false,
      );
      if (!loaded) return;
    }

    try {
      _updateState(_state.copyWith(position: clamped, clearError: true));
      await _engine.seek(clamped);
    } on AppException catch (error) {
      _setError(error.message);
    } catch (_) {
      _setError('Şarkı konumu değiştirilemedi.');
    }
  }

  void clearError() {
    if (_state.errorMessage == null) return;
    _updateState(_state.copyWith(clearError: true));
  }

  /// Reorders the active playback queue using the pre-adjustment `onReorder`
  /// index convention (`newIndex` may equal `queue.length`).
  void reorderQueue(int oldIndex, int newIndex) {
    final queue = _state.queue;
    if (queue.length < 2) return;
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    if (newIndex < 0 || newIndex > queue.length) return;

    var targetIndex = newIndex;
    if (targetIndex > oldIndex) {
      targetIndex -= 1;
    }
    moveQueueItem(oldIndex, targetIndex);
  }

  /// Moves a track from [oldIndex] to final destination [targetIndex]
  /// (matching Flutter's `ReorderableListView.onReorderItem` callback) while
  /// keeping the currently playing track and its live index synchronized.
  void moveQueueItem(int oldIndex, int targetIndex) {
    final queue = _state.queue;
    if (queue.length < 2) return;
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    if (targetIndex < 0 || targetIndex >= queue.length) return;
    if (targetIndex == oldIndex) return;

    final activeId = _state.currentSong?.id;
    final updated = List<Song>.of(queue);
    final moved = updated.removeAt(oldIndex);
    updated.insert(targetIndex, moved);

    final nextCurrentIndex = activeId == null
        ? _state.currentIndex
        : updated.indexWhere((song) => song.id == activeId);

    _updateState(
      _state.copyWith(
        queue: List.unmodifiable(updated),
        currentIndex: nextCurrentIndex,
      ),
    );
  }

  Future<bool> _loadAndPlayAtIndex(
    List<Song> queue,
    int index, {
    required bool autoPlay,
  }) async {
    if (index < 0 || index >= queue.length) return false;

    final song = queue[index];
    final token = ++_loadSequence;
    _pendingIndex = index;

    final exists = await fileExistsCheck(song);
    if (_disposed || token != _loadSequence) return false;

    if (!exists) {
      _pendingIndex = null;
      _loadedInEngine = false;
      try {
        await _engine.stop();
      } catch (_) {}
      _updateState(
        _state.copyWith(
          queue: queue,
          currentIndex: index,
          isPlaying: false,
          isLoading: false,
          position: Duration.zero,
          duration: song.duration,
          errorMessage:
              'Ses dosyası bulunamadı. Dosya silinmiş veya taşınmış olabilir.',
        ),
      );
      return false;
    }

    _pendingIndex = null;
    _updateState(
      _state.copyWith(
        queue: queue,
        currentIndex: index,
        isLoading: true,
        isPlaying: false,
        position: Duration.zero,
        duration: song.duration,
        clearError: true,
      ),
    );

    try {
      final decodedDuration = await _engine.loadFile(
        song.filePath,
        trackId: song.id,
        title: song.title,
        artist: song.artist,
        album: song.album,
        duration: song.duration,
        coverPath: song.coverPath,
        coverAsset: song.coverAsset,
      );
      if (_disposed || token != _loadSequence) return false;

      _loadedInEngine = true;
      _updateState(
        _state.copyWith(
          isLoading: false,
          duration: decodedDuration ?? song.duration,
          position: Duration.zero,
        ),
      );

      if (autoPlay) {
        await _engine.play();
      }
      return true;
    } on AppException catch (error) {
      if (_disposed || token != _loadSequence) return false;
      _loadedInEngine = false;
      _updateState(
        _state.copyWith(
          isLoading: false,
          isPlaying: false,
          errorMessage: error.message,
        ),
      );
      return false;
    } catch (_) {
      if (_disposed || token != _loadSequence) return false;
      _loadedInEngine = false;
      _updateState(
        _state.copyWith(
          isLoading: false,
          isPlaying: false,
          errorMessage:
              'Ses dosyası çalınamadı. Dosya bozuk veya desteklenmiyor olabilir.',
        ),
      );
      return false;
    }
  }

  void _onPositionChanged(Duration position) {
    if (_disposed || !_loadedInEngine) return;
    if (position == _state.position) return;
    _updateState(_state.copyWith(position: position));
  }

  void _onDurationChanged(Duration? duration) {
    if (_disposed || duration == null || duration <= Duration.zero) return;
    if (duration == _state.duration) return;
    _updateState(_state.copyWith(duration: duration));
  }

  void _onPlayingChanged(bool playing) {
    if (_disposed) return;
    if (playing == _state.isPlaying) return;
    _updateState(_state.copyWith(isPlaying: playing));
  }

  Future<void> _onTrackCompleted() async {
    if (_disposed || !_loadedInEngine) return;

    if (_state.hasNext) {
      await skipToNext();
      return;
    }

    // Reached the end of the last track: pause cleanly and reset to 0:00.
    try {
      await _engine.pause();
      await _engine.seek(Duration.zero);
    } catch (_) {}
    _updateState(
      _state.copyWith(
        isPlaying: false,
        position: Duration.zero,
      ),
    );
  }

  void _onExternalStop() {
    if (_disposed) return;
    _pendingIndex = null;
    _loadedInEngine = false;
    _updateState(
      _state.copyWith(
        isPlaying: false,
        isLoading: false,
        position: Duration.zero,
        clearError: true,
      ),
    );
  }

  Duration _clampDuration(Duration value, Duration maxDuration) {
    if (value < Duration.zero) return Duration.zero;
    if (maxDuration > Duration.zero && value > maxDuration) {
      return maxDuration;
    }
    return value;
  }

  void _setError(String message) {
    _updateState(_state.copyWith(errorMessage: message, isLoading: false));
  }

  void _updateState(PlaybackState next) {
    _state = next;
    _engine.updateTransportCapabilities(
      canSkipPrevious: next.hasPrevious || next.position > Duration.zero,
      canSkipNext: next.hasNext,
    );
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _positionSub?.cancel();
    _durationSub?.cancel();
    _playingSub?.cancel();
    _completedSub?.cancel();
    _skipNextSub?.cancel();
    _skipPrevSub?.cancel();
    _externalStopSub?.cancel();
    _engine.dispose();
    super.dispose();
  }
}
