import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../library/domain/song.dart';
import '../data/just_audio_playback_engine.dart';
import '../domain/audio_playback_engine.dart';
import '../domain/playback_state.dart';

/// Centralized playback controller shared across Home, Library, Favorites,
/// Playlists, Mini Player, Queue sheet, Now Playing, Notification, and Lock Screen.
///
/// Owns a single [AudioPlaybackEngine], manages queue synchronization, Shuffle
/// (with original-order preservation), Repeat (`Off -> All -> One -> Off`),
/// auto-advance on track completion, and guards against missing/corrupt MP3s.
class PlayerController extends ChangeNotifier {
  PlayerController({
    AudioPlaybackEngine? engine,
    required this.fileExistsCheck,
    math.Random? random,
  })  : _engine = engine ?? JustAudioPlaybackEngine(),
        _random = random ?? math.Random() {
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
  final math.Random _random;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<void>? _completedSub;
  StreamSubscription<void>? _skipNextSub;
  StreamSubscription<void>? _skipPrevSub;
  StreamSubscription<void>? _externalStopSub;

  PlaybackState _state = const PlaybackState();
  List<Song> _originalQueue = const [];
  bool _loadedInEngine = false;
  int _loadSequence = 0;
  int? _pendingIndex;
  bool _disposed = false;

  PlaybackState get state => _state;
  Song? get currentSong => _state.currentSong;
  String? get activePlaylistId => _state.activePlaylistId;
  bool get isPlaying => _state.isPlaying;
  bool get isLoading => _state.isLoading;
  Duration get position => _state.position;
  Duration get duration => _state.effectiveDuration;
  double get progress => _state.progress;
  bool get hasNext => _state.hasNext;
  bool get hasPrevious => _state.hasPrevious;
  bool get isShuffleEnabled => _state.isShuffleEnabled;
  PlaybackRepeatMode get repeatMode => _state.repeatMode;
  String? get errorMessage => _state.errorMessage;

  /// Keeps the active queue aligned with the persisted library whenever songs
  /// are loaded, imported, or deleted.
  Future<void> syncWithLibrary(List<Song> songs) async {
    _pendingIndex = null;
    if (songs.isEmpty) {
      if (_loadedInEngine || _state.isPlaying) {
        await stop();
      }
      _originalQueue = const [];
      _updateState(
        PlaybackState(
          isShuffleEnabled: _state.isShuffleEnabled,
          repeatMode: _state.repeatMode,
        ),
      );
      return;
    }

    // Preserve an active playlist queue when library updates, only dropping
    // tracks that were permanently deleted from the main library.
    if (_state.activePlaylistId != null) {
      final validIds = songs.map((s) => s.id).toSet();
      final base = _originalQueue.isNotEmpty ? _originalQueue : _state.queue;
      final surviving = base
          .where((s) => validIds.contains(s.id))
          .toList(growable: false);
      if (surviving.length != base.length) {
        await onPlaylistTracksUpdated(
          _state.activePlaylistId!,
          surviving,
          fallbackLibrary: songs,
        );
      }
      return;
    }

    _originalQueue = List<Song>.unmodifiable(songs);
    final current = _state.currentSong;
    if (current == null) {
      // Pre-select the newest song in the Mini Player without auto-playing.
      _loadedInEngine = false;
      final initialQueue = _state.isShuffleEnabled && songs.length > 1
          ? _buildShuffledQueue(songs, pinnedCurrent: songs.first)
          : _originalQueue;
      _updateState(
        PlaybackState(
          queue: initialQueue,
          currentIndex: 0,
          duration: initialQueue.first.duration,
          isShuffleEnabled: _state.isShuffleEnabled,
          repeatMode: _state.repeatMode,
        ),
      );
      return;
    }

    final newOriginalIndex = songs.indexWhere((song) => song.id == current.id);
    if (newOriginalIndex == -1) {
      // Currently selected/playing track was removed from library.
      if (_loadedInEngine || _state.isPlaying) {
        try {
          await _engine.stop();
        } catch (_) {}
      }
      _loadedInEngine = false;
      final nextQueue = _state.isShuffleEnabled && songs.length > 1
          ? _buildShuffledQueue(songs, pinnedCurrent: songs.first)
          : _originalQueue;
      _updateState(
        PlaybackState(
          queue: nextQueue,
          currentIndex: 0,
          duration: nextQueue.first.duration,
          isShuffleEnabled: _state.isShuffleEnabled,
          repeatMode: _state.repeatMode,
        ),
      );
      return;
    }

    if (_state.isShuffleEnabled) {
      final synced = _syncShuffledQueueWithSource(songs, current.id);
      final keptIndex = synced.indexWhere((s) => s.id == current.id);
      _updateState(
        _state.copyWith(
          queue: synced,
          currentIndex: keptIndex >= 0 ? keptIndex : 0,
        ),
      );
      return;
    }

    _updateState(
      _state.copyWith(
        queue: _originalQueue,
        currentIndex: newOriginalIndex,
      ),
    );
  }

  /// Synchronizes playback cleanly when a playlist is deleted.
  Future<void> onPlaylistDeleted(
    String playlistId, {
    List<Song> fallbackLibrary = const [],
  }) async {
    if (_state.activePlaylistId != playlistId) return;

    await stop();
    if (fallbackLibrary.isEmpty) {
      _originalQueue = const [];
      _updateState(
        PlaybackState(
          isShuffleEnabled: _state.isShuffleEnabled,
          repeatMode: _state.repeatMode,
        ),
      );
      return;
    }

    _originalQueue = List<Song>.unmodifiable(fallbackLibrary);
    final nextQueue = _state.isShuffleEnabled && fallbackLibrary.length > 1
        ? _buildShuffledQueue(fallbackLibrary, pinnedCurrent: fallbackLibrary.first)
        : _originalQueue;
    _updateState(
      PlaybackState(
        queue: nextQueue,
        currentIndex: 0,
        duration: nextQueue.first.duration,
        isShuffleEnabled: _state.isShuffleEnabled,
        repeatMode: _state.repeatMode,
      ),
    );
  }

  /// Synchronizes playback cleanly when tracks are added to or removed from
  /// the currently active playlist (interrupt-safe across all surfaces).
  Future<void> onPlaylistTracksUpdated(
    String playlistId,
    List<Song> updatedSongs, {
    List<Song> fallbackLibrary = const [],
  }) async {
    if (_state.activePlaylistId != playlistId) return;

    if (updatedSongs.isEmpty) {
      await onPlaylistDeleted(playlistId, fallbackLibrary: fallbackLibrary);
      return;
    }

    _originalQueue = List<Song>.unmodifiable(updatedSongs);
    final current = _state.currentSong;
    if (current != null) {
      final keptOriginalIndex =
          updatedSongs.indexWhere((s) => s.id == current.id);
      if (keptOriginalIndex != -1) {
        if (_state.isShuffleEnabled) {
          final synced = _syncShuffledQueueWithSource(updatedSongs, current.id);
          final keptIndex = synced.indexWhere((s) => s.id == current.id);
          _updateState(
            _state.copyWith(
              queue: synced,
              currentIndex: keptIndex >= 0 ? keptIndex : 0,
            ),
          );
        } else {
          _updateState(
            _state.copyWith(
              queue: _originalQueue,
              currentIndex: keptOriginalIndex,
            ),
          );
        }
        return;
      }
    }

    // Active song was removed from the active playlist: advance cleanly to the
    // track at the same clamped index (continuing playback if previously playing).
    final wasPlaying = _state.isPlaying;
    final nextQueue = _state.isShuffleEnabled && updatedSongs.length > 1
        ? _buildShuffledQueue(
            updatedSongs,
            pinnedCurrent: updatedSongs[
                _state.currentIndex.clamp(0, updatedSongs.length - 1)],
          )
        : _originalQueue;
    final nextIndex = _state.isShuffleEnabled
        ? 0
        : _state.currentIndex.clamp(0, nextQueue.length - 1);
    await _loadAndPlayAtIndex(
      nextQueue,
      nextIndex,
      autoPlay: wasPlaying,
      playlistId: playlistId,
    );
  }

  /// Toggles Shuffle mode on or off without interrupting the currently playing
  /// track. Turning Shuffle off restores the exact original queue order.
  void toggleShuffle() => setShuffleEnabled(!_state.isShuffleEnabled);

  /// Explicitly enables or disables Shuffle mode on the active playback queue.
  void setShuffleEnabled(bool enabled) {
    if (enabled == _state.isShuffleEnabled) return;
    _pendingIndex = null;

    if (_state.queue.isEmpty) {
      _updateState(_state.copyWith(isShuffleEnabled: enabled));
      return;
    }

    final current = _state.currentSong;
    if (enabled) {
      if (_originalQueue.isEmpty) {
        _originalQueue = List<Song>.unmodifiable(_state.queue);
      }
      final shuffled = _buildShuffledQueue(
        _originalQueue,
        pinnedCurrent: current,
      );
      _updateState(
        _state.copyWith(
          queue: shuffled,
          currentIndex: current != null ? 0 : _state.currentIndex,
          isShuffleEnabled: true,
        ),
      );
      return;
    }

    final restored =
        _originalQueue.isNotEmpty ? _originalQueue : _state.queue;
    final restoredIndex = current == null
        ? _state.currentIndex
        : restored.indexWhere((song) => song.id == current.id);
    _updateState(
      _state.copyWith(
        queue: restored,
        currentIndex: restoredIndex >= 0
            ? restoredIndex
            : restored.isEmpty
                ? -1
                : 0,
        isShuffleEnabled: false,
      ),
    );
  }

  /// Cycles Repeat mode cleanly through `Off -> All -> One -> Off`.
  void cycleRepeatMode() => setRepeatMode(_state.repeatMode.next);

  /// Applies [mode] to both [PlaybackState] and the underlying audio engine.
  void setRepeatMode(PlaybackRepeatMode mode) {
    if (mode == _state.repeatMode) return;
    _updateState(_state.copyWith(repeatMode: mode));
    unawaited(_engine.setRepeatMode(mode));
  }

  /// Loads and starts playing [song], optionally updating the active [queue],
  /// tagging [playlistId], or explicitly setting [enableShuffle].
  Future<bool> playSong(
    Song song, {
    List<Song>? queue,
    String? playlistId,
    bool? enableShuffle,
  }) async {
    final effectiveShuffle = enableShuffle ?? _state.isShuffleEnabled;
    List<Song> activeQueue;
    int index;

    if (queue != null && queue.isNotEmpty) {
      _originalQueue = List<Song>.unmodifiable(queue);
      if (effectiveShuffle && queue.length > 1) {
        activeQueue = _buildShuffledQueue(_originalQueue, pinnedCurrent: song);
        index = activeQueue.indexWhere((item) => item.id == song.id);
      } else {
        activeQueue = _originalQueue;
        index = activeQueue.indexWhere((item) => item.id == song.id);
      }
    } else if (_state.queue.any((item) => item.id == song.id)) {
      activeQueue = _state.queue;
      index = activeQueue.indexWhere((item) => item.id == song.id);
    } else {
      _originalQueue = List<Song>.unmodifiable([song]);
      activeQueue = _originalQueue;
      index = 0;
    }

    if (index == -1) return false;

    final effectivePlaylistId =
        queue != null ? playlistId : _state.activePlaylistId;
    return _loadAndPlayAtIndex(
      activeQueue,
      index,
      autoPlay: true,
      playlistId: effectivePlaylistId,
      updatePlaylistId: queue != null,
      shuffleEnabledOverride: enableShuffle,
    );
  }

  /// Starts a freshly shuffled session from [songs] using the centralized
  /// Shuffle state so Now Playing, Queue, and toggle-off stay completely aligned.
  Future<bool> playShuffled(
    List<Song> songs, {
    String? playlistId,
  }) async {
    if (songs.isEmpty) return false;
    _originalQueue = List<Song>.unmodifiable(songs);
    final shuffled = _buildShuffledQueue(
      _originalQueue,
      avoidFirstId: songs.length > 1 ? _state.currentSong?.id : null,
    );
    return _loadAndPlayAtIndex(
      shuffled,
      0,
      autoPlay: true,
      playlistId: playlistId,
      updatePlaylistId: true,
      shuffleEnabledOverride: true,
    );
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

  /// Advances to the next song in the queue, wrapping cleanly on Repeat All
  /// (and reshuffling without repeating the finishing song when Shuffle is on).
  ///
  /// Uses [_pendingIndex] so rapid consecutive Next presses from the lock
  /// screen or notification advance predictably without losing taps.
  Future<void> skipToNext() async {
    final queue = _state.queue;
    if (queue.isEmpty) return;

    final baseIndex = _pendingIndex ?? _state.currentIndex;
    if (baseIndex < 0) return;

    if (baseIndex < queue.length - 1) {
      await _loadAndPlayAtIndex(queue, baseIndex + 1, autoPlay: true);
      return;
    }

    if (_state.repeatMode == PlaybackRepeatMode.all) {
      if (queue.length == 1) {
        if (_loadedInEngine) {
          await seek(Duration.zero);
          await resume();
        } else {
          await _loadAndPlayAtIndex(queue, 0, autoPlay: true);
        }
        return;
      }

      final nextQueue = _state.isShuffleEnabled
          ? _buildShuffledQueue(
              _originalQueue.isNotEmpty ? _originalQueue : queue,
              avoidFirstId: queue[baseIndex].id,
            )
          : queue;
      await _loadAndPlayAtIndex(nextQueue, 0, autoPlay: true);
    }
  }

  /// Restarts the current track if past 3 seconds, otherwise skips to previous
  /// (wrapping cleanly to the end of the queue when Repeat All is active).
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
      if (_state.repeatMode == PlaybackRepeatMode.all &&
          _state.queue.length > 1) {
        await _loadAndPlayAtIndex(
          _state.queue,
          _state.queue.length - 1,
          autoPlay: true,
        );
        return;
      }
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

    final unmodifiable = List<Song>.unmodifiable(updated);
    if (!_state.isShuffleEnabled) {
      _originalQueue = unmodifiable;
    }

    final nextCurrentIndex = activeId == null
        ? _state.currentIndex
        : unmodifiable.indexWhere((song) => song.id == activeId);

    _updateState(
      _state.copyWith(
        queue: unmodifiable,
        currentIndex: nextCurrentIndex,
      ),
    );
  }

  Future<bool> _loadAndPlayAtIndex(
    List<Song> queue,
    int index, {
    required bool autoPlay,
    String? playlistId,
    bool updatePlaylistId = false,
    bool? shuffleEnabledOverride,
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
          activePlaylistId: updatePlaylistId ? playlistId : null,
          clearActivePlaylist: updatePlaylistId && playlistId == null,
          isShuffleEnabled: shuffleEnabledOverride,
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
        activePlaylistId: updatePlaylistId ? playlistId : null,
        clearActivePlaylist: updatePlaylistId && playlistId == null,
        isShuffleEnabled: shuffleEnabledOverride,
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

    if (_state.repeatMode == PlaybackRepeatMode.one) {
      try {
        await _engine.seek(Duration.zero);
        await _engine.play();
        _updateState(_state.copyWith(position: Duration.zero, isPlaying: true));
      } catch (_) {}
      return;
    }

    if (_state.repeatMode == PlaybackRepeatMode.all) {
      if (_state.queue.length <= 1) {
        try {
          await _engine.seek(Duration.zero);
          await _engine.play();
          _updateState(
            _state.copyWith(position: Duration.zero, isPlaying: true),
          );
        } catch (_) {}
        return;
      }
      await skipToNext();
      return;
    }

    if (_state.currentIndex >= 0 &&
        _state.currentIndex < _state.queue.length - 1) {
      await skipToNext();
      return;
    }

    // Reached the end of the last track with Repeat Off: pause cleanly at 0:00.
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

  /// Builds a shuffled copy of [source].
  ///
  /// - If [pinnedCurrent] is provided, it is placed at index `0` so the
  ///   currently playing song stays uninterrupted while upcoming tracks shuffle.
  /// - If [avoidFirstId] is provided (e.g. starting a new Shuffle + Repeat All
  ///   round), ensures the first track differs from the track that just ended.
  List<Song> _buildShuffledQueue(
    List<Song> source, {
    Song? pinnedCurrent,
    String? avoidFirstId,
  }) {
    if (source.length <= 1) return List<Song>.unmodifiable(source);

    if (pinnedCurrent != null) {
      final others = source
          .where((song) => song.id != pinnedCurrent.id)
          .toList(growable: true)
        ..shuffle(_random);
      return List<Song>.unmodifiable([pinnedCurrent, ...others]);
    }

    final copy = List<Song>.of(source)..shuffle(_random);
    if (avoidFirstId != null && copy.length > 1 && copy.first.id == avoidFirstId) {
      final swapIdx = 1 + _random.nextInt(copy.length - 1);
      final first = copy[0];
      copy[0] = copy[swapIdx];
      copy[swapIdx] = first;
    }
    return List<Song>.unmodifiable(copy);
  }

  /// Preserves the existing shuffled order when [source] is updated, removing
  /// deleted songs and shuffling any newly added ones at the end.
  List<Song> _syncShuffledQueueWithSource(
    List<Song> source,
    String activeSongId,
  ) {
    final byId = {for (final song in source) song.id: song};
    final surviving = <Song>[
      for (final song in _state.queue)
        if (byId.containsKey(song.id)) byId[song.id]!,
    ];
    final seenIds = surviving.map((s) => s.id).toSet();
    final newlyAdded = source
        .where((song) => !seenIds.contains(song.id))
        .toList(growable: true)
      ..shuffle(_random);
    final combined = [...surviving, ...newlyAdded];
    if (combined.any((s) => s.id == activeSongId)) {
      return List<Song>.unmodifiable(combined);
    }
    return _buildShuffledQueue(source);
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
      isShuffleEnabled: next.isShuffleEnabled,
      repeatMode: next.repeatMode,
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
