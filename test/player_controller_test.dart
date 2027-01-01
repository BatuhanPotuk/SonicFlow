import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ses/core/errors/app_exception.dart';
import 'package:ses/core/theme/app_colors.dart';
import 'package:ses/core/utils/file_name_formatter.dart';
import 'package:ses/features/library/domain/song.dart';
import 'package:ses/features/player/data/artwork_color_extractor.dart';
import 'package:ses/features/player/data/background_audio_service.dart';
import 'package:ses/features/player/data/lock_screen_artwork_resolver.dart';
import 'package:ses/features/player/domain/audio_playback_engine.dart';
import 'package:ses/features/player/domain/playback_state.dart';
import 'package:ses/features/player/presentation/player_controller.dart';

class FakeAudioPlaybackEngine implements AudioPlaybackEngine {
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _completedController = StreamController<void>.broadcast();
  final _skipNextController = StreamController<void>.broadcast();
  final _skipPreviousController = StreamController<void>.broadcast();
  final _externalStopController = StreamController<void>.broadcast();

  String? loadedPath;
  String? loadedTrackId;
  String? loadedTitle;
  String? loadedArtist;
  String? loadedAlbum;
  Duration? loadedMetadataDuration;
  String? loadedCoverPath;
  String? loadedCoverAsset;
  Duration currentPosition = Duration.zero;
  Duration nextLoadedDuration = const Duration(minutes: 3, seconds: 30);
  bool failNextLoad = false;
  bool isPlaying = false;
  bool canSkipPrevious = false;
  bool canSkipNext = false;
  bool isShuffleEnabled = false;
  PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off;
  PlaybackRepeatMode engineRepeatMode = PlaybackRepeatMode.off;
  int loadFileCount = 0;
  bool disposed = false;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration?> get durationStream => _durationController.stream;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Stream<void> get skipToNextStream => _skipNextController.stream;

  @override
  Stream<void> get skipToPreviousStream => _skipPreviousController.stream;

  @override
  Stream<void> get externalStopStream => _externalStopController.stream;

  @override
  void updateTransportCapabilities({
    required bool canSkipPrevious,
    required bool canSkipNext,
    bool isShuffleEnabled = false,
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
  }) {
    this.canSkipPrevious = canSkipPrevious;
    this.canSkipNext = canSkipNext;
    this.isShuffleEnabled = isShuffleEnabled;
    this.repeatMode = repeatMode;
  }

  @override
  Future<void> setRepeatMode(PlaybackRepeatMode mode) async {
    engineRepeatMode = mode;
  }

  @override
  Future<Duration?> loadFile(
    String filePath, {
    String? trackId,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    String? coverPath,
    String? coverAsset,
  }) async {
    if (failNextLoad) {
      failNextLoad = false;
      throw const AudioPlaybackException(
        'Ses dosyası çalınamadı. Dosya bozuk veya desteklenmiyor olabilir.',
      );
    }
    loadFileCount++;
    loadedPath = filePath;
    loadedTrackId = trackId;
    loadedTitle = title;
    loadedArtist = artist;
    loadedAlbum = album;
    loadedMetadataDuration = duration;
    loadedCoverPath = coverPath;
    loadedCoverAsset = coverAsset;
    currentPosition = Duration.zero;
    _durationController.add(nextLoadedDuration);
    _positionController.add(Duration.zero);
    return nextLoadedDuration;
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    _playingController.add(false);
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    currentPosition = Duration.zero;
    _playingController.add(false);
    _positionController.add(Duration.zero);
  }

  @override
  Future<void> seek(Duration position) async {
    currentPosition = position;
    _positionController.add(position);
  }

  void emitPosition(Duration position) {
    currentPosition = position;
    _positionController.add(position);
  }

  void emitCompleted() {
    _completedController.add(null);
  }

  void emitExternalPlaying(bool playing) {
    isPlaying = playing;
    _playingController.add(playing);
  }

  void emitNotificationSkipNext() {
    _skipNextController.add(null);
  }

  void emitNotificationSkipPrevious() {
    _skipPreviousController.add(null);
  }

  void emitNotificationStop() {
    isPlaying = false;
    currentPosition = Duration.zero;
    _externalStopController.add(null);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _positionController.close();
    await _durationController.close();
    await _playingController.close();
    await _completedController.close();
    await _skipNextController.close();
    await _skipPreviousController.close();
    await _externalStopController.close();
  }
}

Song _song(String id, String title, {Duration duration = const Duration(minutes: 3)}) {
  return Song(
    id: id,
    title: title,
    artist: 'Test Artist',
    album: 'Test Album',
    duration: duration,
    artworkIndex: 0,
    filePath: '/storage/$id.mp3',
    fileName: '$id.mp3',
  );
}

void main() {
  test('supports play, pause, resume, seek, and stop lifecycle', () async {
    final engine = FakeAudioPlaybackEngine();
    final songs = [_song('1', 'Track One'), _song('2', 'Track Two')];
    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (_) async => true,
    );

    await controller.syncWithLibrary(songs);
    expect(controller.currentSong?.id, '1');
    expect(controller.isPlaying, isFalse);

    final started = await controller.playSong(songs.first, queue: songs);
    expect(started, isTrue);
    expect(engine.loadedPath, '/storage/1.mp3');
    expect(controller.isPlaying, isTrue);

    await controller.seek(const Duration(minutes: 1, seconds: 15));
    expect(controller.position, const Duration(minutes: 1, seconds: 15));

    await controller.togglePlayPause();
    expect(controller.isPlaying, isFalse);

    await controller.togglePlayPause();
    expect(controller.isPlaying, isTrue);

    await controller.stop();
    expect(controller.isPlaying, isFalse);
    expect(controller.position, Duration.zero);

    controller.dispose();
    expect(engine.disposed, isTrue);
  });

  test('skips next/previous and restarts track when position > 3 seconds', () async {
    final engine = FakeAudioPlaybackEngine();
    final songs = [
      _song('1', 'First'),
      _song('2', 'Second'),
      _song('3', 'Third'),
    ];
    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (_) async => true,
    );

    await controller.playSong(songs[0], queue: songs);
    await controller.skipToNext();
    expect(controller.currentSong?.id, '2');
    expect(engine.loadedPath, '/storage/2.mp3');

    // Past 3 seconds: skipToPrevious restarts the current song first.
    engine.emitPosition(const Duration(seconds: 12));
    await Future<void>.delayed(Duration.zero);
    await controller.skipToPrevious();
    expect(controller.currentSong?.id, '2');
    expect(controller.position, Duration.zero);

    // At 0 seconds: skipToPrevious moves to track 1.
    await controller.skipToPrevious();
    expect(controller.currentSong?.id, '1');

    controller.dispose();
  });

  test('auto-advances to next song on completion and resets on final track',
      () async {
    final engine = FakeAudioPlaybackEngine();
    final songs = [_song('1', 'First'), _song('2', 'Second')];
    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (_) async => true,
    );

    await controller.playSong(songs.first, queue: songs);
    engine.emitCompleted();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(controller.currentSong?.id, '2');
    expect(controller.isPlaying, isTrue);

    // Completing last track pauses and resets to 0:00.
    engine.emitCompleted();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(controller.currentSong?.id, '2');
    expect(controller.isPlaying, isFalse);
    expect(controller.position, Duration.zero);

    controller.dispose();
  });

  test('handles missing files, corrupt files, and deleting active track safely',
      () async {
    final engine = FakeAudioPlaybackEngine();
    final missingIds = <String>{'missing'};
    final songs = [
      _song('missing', 'Ghost Track'),
      _song('corrupt', 'Broken MP3'),
      _song('ok', 'Valid Track'),
    ];

    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (song) async => !missingIds.contains(song.id),
    );

    // Missing file error.
    final missingResult = await controller.playSong(songs[0], queue: songs);
    expect(missingResult, isFalse);
    expect(controller.errorMessage, contains('bulunamadı'));
    expect(controller.isPlaying, isFalse);

    // Corrupt file error from engine.
    engine.failNextLoad = true;
    final corruptResult = await controller.playSong(songs[1], queue: songs);
    expect(corruptResult, isFalse);
    expect(controller.errorMessage, contains('bozuk'));
    expect(controller.isPlaying, isFalse);

    // Valid file plays, then deleting it from library stops playback cleanly.
    final okResult = await controller.playSong(songs[2], queue: songs);
    expect(okResult, isTrue);
    expect(controller.isPlaying, isTrue);

    await controller.syncWithLibrary(const []);
    expect(controller.currentSong, isNull);
    expect(controller.isPlaying, isFalse);

    controller.dispose();
  });

  test('forwards track metadata for background session and syncs external pauses',
      () async {
    final engine = FakeAudioPlaybackEngine();
    final track = _song(
      'bg-1',
      'Gece Yolculuğu',
      duration: const Duration(minutes: 4, seconds: 12),
    );
    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (_) async => true,
    );

    await controller.playSong(track, queue: [track]);
    expect(engine.loadedTrackId, 'bg-1');
    expect(engine.loadedTitle, 'Gece Yolculuğu');
    expect(engine.loadedArtist, 'Test Artist');
    expect(engine.loadedAlbum, 'Test Album');
    expect(engine.loadedMetadataDuration, const Duration(minutes: 4, seconds: 12));
    expect(controller.isPlaying, isTrue);

    // Simulates headphone unplug or OS audio focus interruption in background.
    engine.emitExternalPlaying(false);
    await Future<void>.delayed(Duration.zero);
    expect(controller.isPlaying, isFalse);
    expect(controller.currentSong?.id, 'bg-1');

    // Simulates transient interruption ending and resuming playback cleanly.
    engine.emitExternalPlaying(true);
    await Future<void>.delayed(Duration.zero);
    expect(controller.isPlaying, isTrue);

    controller.dispose();
  });

  test('reorders queue via drag-and-drop while keeping active track index intact',
      () async {
    final engine = FakeAudioPlaybackEngine();
    final songs = [
      _song('1', 'Track One'),
      _song('2', 'Track Two'),
      _song('3', 'Track Three'),
      _song('4', 'Track Four'),
    ];
    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (_) async => true,
    );

    await controller.playSong(songs[1], queue: songs);
    expect(controller.currentSong?.id, '2');
    expect(controller.state.currentIndex, 1);

    // Move Track Four (index 3) above Track Two (index 0).
    controller.reorderQueue(3, 0);
    expect(
      controller.state.queue.map((s) => s.id).toList(),
      ['4', '1', '2', '3'],
    );
    expect(controller.currentSong?.id, '2');
    expect(controller.state.currentIndex, 2);
    expect(controller.isPlaying, isTrue);

    // Move active Track Two (index 2) to the end (ReorderableListView sends newIndex=4).
    controller.reorderQueue(2, 4);
    expect(
      controller.state.queue.map((s) => s.id).toList(),
      ['4', '1', '3', '2'],
    );
    expect(controller.currentSong?.id, '2');
    expect(controller.state.currentIndex, 3);
    expect(controller.isPlaying, isTrue);

    controller.dispose();
  });

  test('ArtworkColorExtractor keeps >= 4.5:1 WCAG contrast for all cover hues',
      () {
    const extremeInputs = <Color>[
      Colors.white,
      Colors.black,
      Color(0xFFFFFF00), // bright neon yellow
      Color(0xFF00FF66), // bright green
      Color(0xFFFF2E93), // hot pink
      Color(0xFF38BDF8), // sky blue
      Color(0xFF3B82F6), // SonicFlow electric blue
    ];

    for (final raw in extremeInputs) {
      final tint = ArtworkColorExtractor.toSafeAmbientTint(raw);
      final primaryContrast = ArtworkColorExtractor.contrastRatio(
        AppColors.textPrimary,
        tint,
      );
      final secondaryContrast = ArtworkColorExtractor.contrastRatio(
        AppColors.textSecondary,
        tint,
      );
      expect(
        primaryContrast,
        greaterThanOrEqualTo(4.5),
        reason: 'Primary text contrast failed for $raw -> $tint',
      );
      expect(
        secondaryContrast,
        greaterThanOrEqualTo(4.5),
        reason: 'Secondary text contrast failed for $raw -> $tint',
      );
    }
  });

  test('syncs notification Next/Previous/Stop actions and transport capabilities',
      () async {
    final engine = FakeAudioPlaybackEngine();
    final songs = [
      _song('1', 'Track One'),
      _song('2', 'Track Two'),
      _song('3', 'Track Three'),
    ];
    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (_) async => true,
    );

    await controller.playSong(songs.first, queue: songs);
    expect(engine.canSkipPrevious, isFalse);
    expect(engine.canSkipNext, isTrue);

    // Notification panel: Next -> advances to Track Two, both prev & next enabled.
    engine.emitNotificationSkipNext();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong?.id, '2');
    expect(engine.canSkipPrevious, isTrue);
    expect(engine.canSkipNext, isTrue);

    // Notification panel: Next again -> Track Three, next becomes disabled.
    engine.emitNotificationSkipNext();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong?.id, '3');
    expect(engine.canSkipPrevious, isTrue);
    expect(engine.canSkipNext, isFalse);

    // Notification panel: Previous -> returns to Track Two.
    engine.emitNotificationSkipPrevious();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong?.id, '2');
    expect(controller.isPlaying, isTrue);

    // Notification panel: Stop -> resets playback cleanly without looping.
    engine.emitPosition(const Duration(seconds: 42));
    await Future<void>.delayed(Duration.zero);
    engine.emitNotificationStop();
    await Future<void>.delayed(Duration.zero);
    expect(controller.isPlaying, isFalse);
    expect(controller.position, Duration.zero);

    controller.dispose();
  });

  test('forwards cover artwork paths and handles rapid/boundary lock screen controls',
      () async {
    final engine = FakeAudioPlaybackEngine();
    final songs = [
      const Song(
        id: 'ls-1',
        title: 'Gece Işıkları',
        artist: 'Kuzey',
        album: 'Bilinmeyen Albüm',
        duration: Duration(minutes: 3, seconds: 10),
        artworkIndex: 0,
        filePath: '/storage/ls-1.mp3',
        fileName: 'ls-1.mp3',
        coverPath: '/storage/covers/ls-1.jpg',
      ),
      const Song(
        id: 'ls-2',
        title: 'Yarım Kalan',
        artist: 'Mavi',
        album: 'Kıyı',
        duration: Duration(minutes: 4, seconds: 5),
        artworkIndex: 1,
        filePath: '/storage/ls-2.mp3',
        fileName: 'ls-2.mp3',
        coverAsset: 'assets/covers/gece_yolculugu.jpg',
      ),
      const Song(
        id: 'ls-3',
        title: 'Son Durak',
        artist: 'Ada',
        album: 'Kıyı',
        duration: Duration(minutes: 2, seconds: 50),
        artworkIndex: 2,
        filePath: '/storage/ls-3.mp3',
        fileName: 'ls-3.mp3',
      ),
    ];

    final controller = PlayerController(
      engine: engine,
      fileExistsCheck: (_) async => true,
    );

    // Empty queue safety: lock-screen actions must never crash.
    engine.emitNotificationSkipNext();
    engine.emitNotificationSkipPrevious();
    engine.emitNotificationStop();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong, isNull);
    expect(controller.isPlaying, isFalse);

    // Play first track and verify coverPath forwarding.
    await controller.playSong(songs[0], queue: songs);
    expect(engine.loadedCoverPath, '/storage/covers/ls-1.jpg');
    expect(engine.loadedCoverAsset, isNull);

    // Boundary check: Previous on first track stays at index 0 cleanly.
    engine.emitNotificationSkipPrevious();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong?.id, 'ls-1');

    // Rapid consecutive lock-screen skips: Next -> Next -> Prev -> Next.
    engine.emitNotificationSkipNext();
    engine.emitNotificationSkipNext();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong?.id, 'ls-3');
    expect(engine.loadedCoverPath, isNull);
    expect(engine.loadedCoverAsset, isNull);

    // Boundary check: Next on last track stays at index 2 cleanly.
    engine.emitNotificationSkipNext();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong?.id, 'ls-3');
    expect(controller.isPlaying, isTrue);

    // Previous moves cleanly to track 2 and forwards coverAsset.
    engine.emitNotificationSkipPrevious();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSong?.id, 'ls-2');
    expect(engine.loadedCoverAsset, 'assets/covers/gece_yolculugu.jpg');

    controller.dispose();
  });

  test('SonicFlowAudioHandler.buildMediaItem sanitizes empty/missing metadata and preserves artUri',
      () {
    final fallbackUri = Uri.file('/tmp/default_cover_v1.png');

    final emptyItem = SonicFlowAudioHandler.buildMediaItem(
      id: 'empty-1',
      title: '   ',
      artist: '',
      album: FileNameFormatter.unknownAlbum,
      duration: Duration.zero,
      artUri: fallbackUri,
    );
    expect(emptyItem.title, 'SonicFlow');
    expect(emptyItem.artist, FileNameFormatter.unknownArtist);
    expect(emptyItem.album, isNull);
    expect(emptyItem.duration, isNull);
    expect(emptyItem.artUri, fallbackUri);

    final fullUri = Uri.file('/storage/covers/real.jpg');
    final richItem = SonicFlowAudioHandler.buildMediaItem(
      id: 'rich-1',
      title: '  Çok Uzun Bir Senfonik Başlık (Remastered 2026)  ',
      artist: '  Kuzey Orkestrası  ',
      album: '  Gece Kayıtları  ',
      duration: const Duration(minutes: 5, seconds: 12),
      artUri: fullUri,
    );
    expect(richItem.title, 'Çok Uzun Bir Senfonik Başlık (Remastered 2026)');
    expect(richItem.artist, 'Kuzey Orkestrası');
    expect(richItem.album, 'Gece Kayıtları');
    expect(richItem.duration, const Duration(minutes: 5, seconds: 12));
    expect(richItem.artUri, fullUri);
  });

  test('LockScreenArtworkResolver resolves existing cover files and ignores missing paths safely',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('sonicflow_art_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final validCover = File('${tempDir.path}/cover.jpg');
    await validCover.writeAsBytes([0xFF, 0xD8, 0xFF, 0xD9]);

    final resolved = LockScreenArtworkResolver.resolveCachedSync(
      coverPath: validCover.path,
    );
    expect(resolved, isNotNull);
    expect(resolved!.scheme, 'file');
    expect(File(resolved.toFilePath()).existsSync(), isTrue);

    final missingResolved = LockScreenArtworkResolver.resolveCachedSync(
      coverPath: '${tempDir.path}/does_not_exist.jpg',
    );
    expect(missingResolved, isNull);
  });

  test(
    'plays playlist queue and stays interrupt-safe when active track is removed or active playlist is deleted',
    () async {
      final engine = FakeAudioPlaybackEngine();
      final library = [
        _song('1', 'Track One'),
        _song('2', 'Track Two'),
        _song('3', 'Track Three'),
      ];
      final playlistQueue = [library[0], library[1]];
      final controller = PlayerController(
        engine: engine,
        fileExistsCheck: (_) async => true,
      );

      // Start playback from playlist.
      await controller.playSong(
        playlistQueue.first,
        queue: playlistQueue,
        playlistId: 'pl-1',
      );
      expect(controller.activePlaylistId, 'pl-1');
      expect(controller.currentSong?.id, '1');
      expect(controller.isPlaying, isTrue);
      expect(engine.canSkipNext, isTrue);

      // Remove currently playing Track One from active playlist -> advances cleanly to Track Two.
      await controller.onPlaylistTracksUpdated(
        'pl-1',
        [library[1]],
        fallbackLibrary: library,
      );
      expect(controller.activePlaylistId, 'pl-1');
      expect(controller.currentSong?.id, '2');
      expect(controller.isPlaying, isTrue);
      expect(engine.canSkipNext, isFalse);

      // Delete active playlist -> stops cleanly and falls back to library without crash.
      await controller.onPlaylistDeleted('pl-1', fallbackLibrary: library);
      expect(controller.activePlaylistId, isNull);
      expect(controller.isPlaying, isFalse);
      expect(controller.currentSong?.id, '1');

      controller.dispose();
    },
  );

  test(
    'Shuffle preserves current song without interrupting playback, supports Next/Previous, and restores original queue on disable',
    () async {
      final engine = FakeAudioPlaybackEngine();
      final songs = [
        _song('1', 'Track One'),
        _song('2', 'Track Two'),
        _song('3', 'Track Three'),
        _song('4', 'Track Four'),
        _song('5', 'Track Five'),
      ];
      final controller = PlayerController(
        engine: engine,
        fileExistsCheck: (_) async => true,
        random: math.Random(42),
      );

      // Start on Track Three (index 2).
      await controller.playSong(songs[2], queue: songs);
      final loadsBeforeShuffle = engine.loadFileCount;
      expect(controller.currentSong?.id, '3');
      expect(controller.isPlaying, isTrue);
      expect(controller.isShuffleEnabled, isFalse);

      // 1 & 5. Enable Shuffle -> Track Three stays active & uninterrupted at index 0.
      controller.toggleShuffle();
      expect(controller.isShuffleEnabled, isTrue);
      expect(engine.isShuffleEnabled, isTrue);
      expect(controller.currentSong?.id, '3');
      expect(controller.state.currentIndex, 0);
      expect(controller.isPlaying, isTrue);
      expect(engine.loadFileCount, loadsBeforeShuffle);
      expect(controller.state.queue.map((s) => s.id).toSet(), {'1', '2', '3', '4', '5'});

      // 3 & 4. Next & Previous traverse the shuffled queue consistently.
      final expectedSecondId = controller.state.queue[1].id;
      final expectedThirdId = controller.state.queue[2].id;
      expect(expectedSecondId, isNot('3'));
      await controller.skipToNext();
      expect(controller.currentSong?.id, expectedSecondId);
      await controller.skipToNext();
      expect(controller.currentSong?.id, expectedThirdId);
      await controller.skipToPrevious();
      expect(controller.currentSong?.id, expectedSecondId);

      // 2 & 6. Disable Shuffle -> restores exact original order and locates active track cleanly.
      controller.toggleShuffle();
      expect(controller.isShuffleEnabled, isFalse);
      expect(engine.isShuffleEnabled, isFalse);
      expect(
        controller.state.queue.map((s) => s.id).toList(),
        ['1', '2', '3', '4', '5'],
      );
      expect(controller.currentSong?.id, expectedSecondId);
      expect(
        controller.state.currentIndex,
        ['1', '2', '3', '4', '5'].indexOf(expectedSecondId),
      );
      expect(controller.isPlaying, isTrue);

      controller.dispose();
    },
  );

  test(
    'Repeat cycles Off -> All -> One -> Off, syncs engine & notification/lock screen, and handles completion accurately',
    () async {
      final engine = FakeAudioPlaybackEngine();
      final songs = [
        _song('1', 'Track One'),
        _song('2', 'Track Two'),
      ];
      final controller = PlayerController(
        engine: engine,
        fileExistsCheck: (_) async => true,
      );

      await controller.playSong(songs[1], queue: songs);
      expect(controller.repeatMode, PlaybackRepeatMode.off);
      expect(engine.canSkipNext, isFalse);

      // 10. Off -> All -> One -> Off cycle.
      controller.cycleRepeatMode();
      expect(controller.repeatMode, PlaybackRepeatMode.all);
      expect(engine.repeatMode, PlaybackRepeatMode.all);
      expect(engine.engineRepeatMode, PlaybackRepeatMode.all);
      // Repeat All enables Next even on the last track (synced to notification & lock screen).
      expect(engine.canSkipNext, isTrue);

      // 8 & 11. Track completion on final track with Repeat All wraps cleanly to Track One.
      engine.emitCompleted();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.currentSong?.id, '1');
      expect(controller.isPlaying, isTrue);

      // 14 & 15. Lock screen / Notification Previous on index 0 wraps to last track under Repeat All.
      engine.emitNotificationSkipPrevious();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.currentSong?.id, '2');
      expect(controller.isPlaying, isTrue);

      // Switch to Repeat One.
      controller.cycleRepeatMode();
      expect(controller.repeatMode, PlaybackRepeatMode.one);
      expect(engine.engineRepeatMode, PlaybackRepeatMode.one);
      expect(engine.repeatMode, PlaybackRepeatMode.one);

      // 9. Track completion on Repeat One restarts the exact same track from 0:00.
      engine.emitPosition(const Duration(minutes: 2));
      await Future<void>.delayed(Duration.zero);
      engine.emitCompleted();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.currentSong?.id, '2');
      expect(controller.position, Duration.zero);
      expect(controller.isPlaying, isTrue);

      // Switch back to Repeat Off.
      controller.cycleRepeatMode();
      expect(controller.repeatMode, PlaybackRepeatMode.off);
      expect(engine.engineRepeatMode, PlaybackRepeatMode.off);
      expect(engine.canSkipNext, isFalse);

      // 7. Track completion on final track with Repeat Off pauses and resets to 0:00.
      engine.emitCompleted();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.currentSong?.id, '2');
      expect(controller.isPlaying, isFalse);
      expect(controller.position, Duration.zero);

      controller.dispose();
    },
  );

  test(
    'Shuffle + Repeat All together avoid back-to-back repeats across rounds, and handles single-track & empty queues safely',
    () async {
      final engine = FakeAudioPlaybackEngine();
      final controller = PlayerController(
        engine: engine,
        fileExistsCheck: (_) async => true,
        random: math.Random(7),
      );

      // Empty queue safety on rapid Shuffle / Repeat toggles.
      controller.toggleShuffle();
      controller.cycleRepeatMode();
      controller.cycleRepeatMode();
      controller.cycleRepeatMode();
      controller.toggleShuffle();
      expect(controller.currentSong, isNull);
      expect(controller.isShuffleEnabled, isFalse);
      expect(controller.repeatMode, PlaybackRepeatMode.off);

      // Single-song queue with Shuffle + Repeat All restarts cleanly without crash.
      final solo = [_song('solo', 'Solo Track')];
      await controller.playSong(solo.first, queue: solo);
      controller.toggleShuffle();
      controller.setRepeatMode(PlaybackRepeatMode.all);
      engine.emitPosition(const Duration(minutes: 1));
      await Future<void>.delayed(Duration.zero);
      engine.emitCompleted();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.currentSong?.id, 'solo');
      expect(controller.position, Duration.zero);
      expect(controller.isPlaying, isTrue);

      // Multi-song playlist queue with Shuffle + Repeat All -> wrapping round never
      // repeats the finishing track immediately at index 0.
      final playlist = [
        _song('p1', 'Playlist 1'),
        _song('p2', 'Playlist 2'),
        _song('p3', 'Playlist 3'),
      ];
      await controller.playShuffled(playlist, playlistId: 'pl-shuffle');
      expect(controller.isShuffleEnabled, isTrue);
      expect(controller.activePlaylistId, 'pl-shuffle');

      // Advance to the end of the first shuffled round.
      await controller.skipToNext();
      await controller.skipToNext();
      final lastTrackOfRound1 = controller.currentSong!.id;

      // Wrap via notification Next -> starts new shuffled round with a different first track.
      engine.emitNotificationSkipNext();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.state.currentIndex, 0);
      expect(controller.currentSong?.id, isNot(lastTrackOfRound1));
      expect(controller.isPlaying, isTrue);

      // Disabling Shuffle restores the exact original playlist order.
      controller.toggleShuffle();
      expect(
        controller.state.queue.map((s) => s.id).toList(),
        ['p1', 'p2', 'p3'],
      );

      controller.dispose();
    },
  );
}
