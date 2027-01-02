import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_name_formatter.dart';
import '../domain/playback_state.dart';
import 'lock_screen_artwork_resolver.dart';

/// Android/iOS background audio handler backed by a single `just_audio`
/// [AudioPlayer] and managed by `audio_service`.
///
/// Day 8: foreground mediaPlayback service, audio focus, interruption &
/// headphone-unplug handling.
/// Day 9: interactive notification panel controls (Play / Pause / Next /
/// Previous / Stop / Seek) synced bidirectionally with [PlayerController].
/// Day 10: Android lock screen media card metadata (sanitized title/artist/
/// album, live duration sync for lock-screen seekbar, local/fallback `artUri`
/// with stale-token protection, and monochrome status/lock-screen icon).
class SonicFlowAudioHandler extends BaseAudioHandler {
  factory SonicFlowAudioHandler({AudioPlayer? audioPlayer}) {
    final equalizer = AndroidEqualizer();
    final loudnessEnhancer = AndroidLoudnessEnhancer();
    final player = audioPlayer ??
        AudioPlayer(
          handleInterruptions: false,
          androidApplyAudioAttributes: true,
          audioPipeline: AudioPipeline(
            androidAudioEffects: [equalizer, loudnessEnhancer],
          ),
        );
    return SonicFlowAudioHandler._internal(
      player,
      androidEqualizer: equalizer,
      androidLoudnessEnhancer: loudnessEnhancer,
    );
  }

  SonicFlowAudioHandler._internal(
    this._player, {
    required this.androidEqualizer,
    required this.androidLoudnessEnhancer,
  }) {
    _playbackEventSub = _player.playbackEventStream.listen(_broadcastState);
    _playingSub = _player.playingStream.listen((_) {
      _broadcastState(_player.playbackEvent);
    });
    _durationSub = _player.durationStream.listen(_onDurationUpdated);
  }

  static const double _duckVolume = 0.3;

  final AudioPlayer _player;

  /// Native Android equalizer effect attached to the single [AudioPlayer] pipeline.
  final AndroidEqualizer androidEqualizer;

  /// Native Android loudness enhancer attached to the single [AudioPlayer] pipeline.
  final AndroidLoudnessEnhancer androidLoudnessEnhancer;

  double _baseVolume = 1.0;
  bool _isDucked = false;

  /// Sets the base playback volume (used for negative preamp attenuation on
  /// fallback devices where `LoudnessEnhancer` only accepts >= 0 dB) while
  /// preserving audio-focus ducking cleanly.
  Future<void> setBaseVolume(double volume) async {
    _baseVolume = volume.clamp(0.05, 1.0);
    await _player.setVolume(_isDucked ? _baseVolume * _duckVolume : _baseVolume);
  }
  final StreamController<void> _skipNextController =
      StreamController<void>.broadcast();
  final StreamController<void> _skipPreviousController =
      StreamController<void>.broadcast();
  final StreamController<void> _externalStopController =
      StreamController<void>.broadcast();

  AudioSession? _audioSession;
  StreamSubscription<PlaybackEvent>? _playbackEventSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  bool _resumeAfterInterruption = false;
  bool _canSkipPrevious = false;
  bool _canSkipNext = false;
  bool _isShuffleEnabled = false;
  PlaybackRepeatMode _repeatMode = PlaybackRepeatMode.off;
  bool _suppressNextStopBroadcast = false;
  int _metadataToken = 0;

  AudioPlayer get player => _player;

  /// Emits whenever Next is pressed from the lock screen, notification, or headset.
  Stream<void> get skipToNextStream => _skipNextController.stream;

  /// Emits whenever Previous is pressed from the lock screen, notification, or headset.
  Stream<void> get skipToPreviousStream => _skipPreviousController.stream;

  /// Emits whenever Stop is pressed externally from the notification panel.
  Stream<void> get externalStopStream => _externalStopController.stream;

  /// Builds a sanitized [MediaItem] safe for Android lock screen & notification
  /// surfaces even when metadata fields are empty, whitespace, or placeholders.
  @visibleForTesting
  static MediaItem buildMediaItem({
    required String id,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    Uri? artUri,
  }) {
    final cleanTitle = title?.trim() ?? '';
    final cleanArtist = artist?.trim() ?? '';
    final cleanAlbum = album?.trim() ?? '';
    final effectiveAlbum = cleanAlbum.isEmpty ||
            cleanAlbum == FileNameFormatter.unknownAlbum
        ? null
        : cleanAlbum;
    final effectiveDuration =
        (duration != null && duration > Duration.zero) ? duration : null;

    return MediaItem(
      id: id,
      title: cleanTitle.isNotEmpty ? cleanTitle : 'SonicFlow',
      artist: cleanArtist.isNotEmpty
          ? cleanArtist
          : FileNameFormatter.unknownArtist,
      album: effectiveAlbum,
      duration: effectiveDuration,
      artUri: artUri,
    );
  }

  /// Updates Previous/Next capabilities and Shuffle/Repeat state on lock screen
  /// & notification surfaces.
  void updateTransportCapabilities({
    required bool canSkipPrevious,
    required bool canSkipNext,
    bool isShuffleEnabled = false,
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
  }) {
    if (_canSkipPrevious == canSkipPrevious &&
        _canSkipNext == canSkipNext &&
        _isShuffleEnabled == isShuffleEnabled &&
        _repeatMode == repeatMode) {
      return;
    }
    _canSkipPrevious = canSkipPrevious;
    _canSkipNext = canSkipNext;
    _isShuffleEnabled = isShuffleEnabled;
    _repeatMode = repeatMode;
    _broadcastState(_player.playbackEvent);
  }

  /// Syncs native `just_audio` single-track looping with SonicFlow's repeat mode.
  Future<void> setRepeatModeState(PlaybackRepeatMode mode) async {
    _repeatMode = mode;
    await _player.setLoopMode(
      mode == PlaybackRepeatMode.one ? LoopMode.one : LoopMode.off,
    );
    _broadcastState(_player.playbackEvent);
  }

  /// Configures the platform audio session for music playback and listens for
  /// headphone unplugging ("becoming noisy") and system audio interruptions.
  Future<void> configureAudioSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _audioSession = session;

    await _becomingNoisySub?.cancel();
    _becomingNoisySub = session.becomingNoisyEventStream.listen((_) {
      if (_player.playing) {
        unawaited(pause());
      }
    });

    await _interruptionSub?.cancel();
    _interruptionSub = session.interruptionEventStream.listen(
      _handleInterruption,
    );
  }

  /// Loads a local MP3 file and publishes full lock-screen & notification
  /// [MediaItem] metadata (title, artist, album, true duration, and local or
  /// SonicFlow default fallback `artUri`).
  Future<Duration?> loadAudioFile(
    String filePath, {
    String? trackId,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    String? coverPath,
    String? coverAsset,
  }) async {
    final token = ++_metadataToken;
    final decodedDuration = await _player.setFilePath(filePath);
    if (token != _metadataToken) return decodedDuration;

    final effectiveDuration =
        (decodedDuration != null && decodedDuration > Duration.zero)
            ? decodedDuration
            : duration;
    final immediateArtUri = LockScreenArtworkResolver.resolveCachedSync(
      coverPath: coverPath,
    );

    final initialItem = buildMediaItem(
      id: trackId ?? filePath,
      title: title,
      artist: artist,
      album: album,
      duration: effectiveDuration,
      artUri: immediateArtUri,
    );
    mediaItem.add(initialItem);
    _broadcastState(_player.playbackEvent);

    // Resolve full artwork (including bundled asset or generated SonicFlow
    // default cover) asynchronously without blocking playback startup, guarded
    // by [_metadataToken] so rapid lock-screen skips can never race.
    unawaited(
      _resolveAndPublishArtwork(
        token: token,
        baseItem: initialItem,
        coverPath: coverPath,
        coverAsset: coverAsset,
      ),
    );

    return decodedDuration;
  }

  Future<void> _resolveAndPublishArtwork({
    required int token,
    required MediaItem baseItem,
    String? coverPath,
    String? coverAsset,
  }) async {
    final resolvedUri = await LockScreenArtworkResolver.resolve(
      coverPath: coverPath,
      coverAsset: coverAsset,
    );
    if (token != _metadataToken || resolvedUri == null) return;

    final current = mediaItem.value ?? baseItem;
    if (current.id != baseItem.id) return;
    if (current.artUri == resolvedUri) return;

    mediaItem.add(current.copyWith(artUri: resolvedUri));
  }

  void _onDurationUpdated(Duration? duration) {
    if (duration == null || duration <= Duration.zero) return;
    final current = mediaItem.value;
    if (current == null || current.duration == duration) return;
    // Keeps Android 13+ lock-screen seekbar enabled once true duration decodes.
    mediaItem.add(current.copyWith(duration: duration));
  }

  @override
  Future<void> play() async {
    await BackgroundAudioService.ensureNotificationPermission();
    _resumeAfterInterruption = false;
    _isDucked = false;
    await _player.setVolume(_baseVolume);
    final session = _audioSession;
    if (session != null) {
      final granted = await session.setActive(true);
      if (!granted) return;
    }
    unawaited(
      _player.play().catchError((Object error) {
        debugPrint('SonicFlowAudioHandler play error: $error');
      }),
    );
  }

  @override
  Future<void> pause() async {
    _resumeAfterInterruption = false;
    await _player.pause();
  }

  /// Stops playback on behalf of the in-app controller without looping an
  /// external-stop notification back into [PlayerController].
  Future<void> stopFromApp() async {
    _suppressNextStopBroadcast = true;
    try {
      await stop();
    } finally {
      _suppressNextStopBroadcast = false;
    }
  }

  @override
  Future<void> stop() async {
    final notifyController = !_suppressNextStopBroadcast;
    _resumeAfterInterruption = false;
    await _player.stop();
    await _audioSession?.setActive(false);
    await super.stop();
    if (notifyController && !_externalStopController.isClosed) {
      _externalStopController.add(null);
    }
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _broadcastState(_player.playbackEvent);
  }

  @override
  Future<void> skipToNext() async {
    if (!_skipNextController.isClosed) {
      _skipNextController.add(null);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (!_skipPreviousController.isClosed) {
      _skipPreviousController.add(null);
    }
  }

  @override
  Future<void> onTaskRemoved() async {
    // Keep playing in background if actively playing; stop cleanly if paused
    // so no idle foreground service lingers after swiping the app away.
    if (!_player.playing) {
      await stop();
    }
  }

  void _handleInterruption(AudioInterruptionEvent event) {
    if (event.begin) {
      switch (event.type) {
        case AudioInterruptionType.duck:
          _isDucked = true;
          unawaited(_player.setVolume(_baseVolume * _duckVolume));
        case AudioInterruptionType.pause:
          _resumeAfterInterruption = _player.playing;
          if (_player.playing) {
            unawaited(_player.pause());
          }
        case AudioInterruptionType.unknown:
          _resumeAfterInterruption = false;
          if (_player.playing) {
            unawaited(_player.pause());
          }
      }
      return;
    }

    switch (event.type) {
      case AudioInterruptionType.duck:
        _isDucked = false;
        unawaited(_player.setVolume(_baseVolume));
      case AudioInterruptionType.pause:
        if (_resumeAfterInterruption) {
          _resumeAfterInterruption = false;
          unawaited(play());
        }
      case AudioInterruptionType.unknown:
        _resumeAfterInterruption = false;
    }
  }

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    final controls = <MediaControl>[
      if (_canSkipPrevious) MediaControl.skipToPrevious,
      if (playing) MediaControl.pause else MediaControl.play,
      if (_canSkipNext) MediaControl.skipToNext,
      MediaControl.stop,
    ];

    final compactIndices = <int>[
      for (var i = 0; i < controls.length && i < 3; i++)
        if (controls[i] != MediaControl.stop || controls.length <= 2) i,
    ];

    final systemActions = <MediaAction>{
      MediaAction.seek,
      MediaAction.play,
      MediaAction.pause,
      MediaAction.playPause,
      MediaAction.stop,
      if (_canSkipPrevious) MediaAction.skipToPrevious,
      if (_canSkipNext) MediaAction.skipToNext,
    };

    playbackState.add(
      playbackState.value.copyWith(
        controls: controls,
        systemActions: systemActions,
        androidCompactActionIndices: compactIndices,
        processingState: _mapProcessingState(_player.processingState),
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: event.currentIndex,
        repeatMode: _mapRepeatMode(_repeatMode),
        shuffleMode: _isShuffleEnabled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }

  AudioServiceRepeatMode _mapRepeatMode(PlaybackRepeatMode mode) {
    return switch (mode) {
      PlaybackRepeatMode.off => AudioServiceRepeatMode.none,
      PlaybackRepeatMode.all => AudioServiceRepeatMode.all,
      PlaybackRepeatMode.one => AudioServiceRepeatMode.one,
    };
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    return switch (state) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
  }

  /// Releases subscriptions and the underlying [AudioPlayer].
  Future<void> disposeResources() async {
    await _playbackEventSub?.cancel();
    await _playingSub?.cancel();
    await _durationSub?.cancel();
    await _becomingNoisySub?.cancel();
    await _interruptionSub?.cancel();
    await _skipNextController.close();
    await _skipPreviousController.close();
    await _externalStopController.close();
    await _audioSession?.setActive(false);
    await _player.dispose();
  }
}

/// Initializes the single app-wide [SonicFlowAudioHandler] on mobile platforms
/// and handles the Android 13+ notification permission prompt once per session.
abstract final class BackgroundAudioService {
  static const String _androidChannelId = 'com.example.ses.channel.audio';
  static const String _androidChannelName = 'SonicFlow Müzik Kontrolleri';
  static const String _androidChannelDescription =
      'Bildirim paneli ve kilit ekranı müzik kontrolleri';
  static const MethodChannel _notificationChannel = MethodChannel(
    'com.example.ses/notifications',
  );

  static SonicFlowAudioHandler? _instance;
  static bool _permissionPrompted = false;

  static SonicFlowAudioHandler? get instance => _instance;

  /// Requests Android 13+ `POST_NOTIFICATIONS` permission at most once per
  /// session so playback notifications & lock screen cards appear cleanly.
  static Future<void> ensureNotificationPermission() async {
    if (_permissionPrompted || kIsWeb || !Platform.isAndroid) return;
    _permissionPrompted = true;
    try {
      await _notificationChannel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
    } catch (error) {
      debugPrint('Notification permission request skipped: $error');
    }
  }

  /// Bootstraps `audio_service` once at app startup on Android/iOS.
  ///
  /// Returns `null` on unsupported platforms (Web/Desktop) or if initialization
  /// fails, allowing [JustAudioPlaybackEngine] to fall back cleanly.
  static Future<SonicFlowAudioHandler?> init() async {
    if (_instance != null) return _instance;
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return null;
    }

    try {
      final handler = await AudioService.init<SonicFlowAudioHandler>(
        builder: SonicFlowAudioHandler.new,
        config: const AudioServiceConfig(
          androidNotificationChannelId: _androidChannelId,
          androidNotificationChannelName: _androidChannelName,
          androidNotificationChannelDescription: _androidChannelDescription,
          androidNotificationIcon: 'drawable/ic_stat_sonicflow',
          notificationColor: AppColors.primary,
          androidNotificationClickStartsActivity: true,
          // Memory-safe downscale for full-card Android 13+ lock screen artwork.
          artDownscaleWidth: 512,
          artDownscaleHeight: 512,
          preloadArtwork: true,
          // Keep foreground service alive across track transitions and pauses
          // to avoid Android 12–17 background foreground-start restrictions.
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: false,
        ),
      );
      await handler.configureAudioSession();
      // Pre-warm default fallback cover in cache without blocking app startup.
      unawaited(LockScreenArtworkResolver.resolve());
      _instance = handler;
      return handler;
    } catch (error) {
      debugPrint('BackgroundAudioService.init failed: $error');
      return null;
    }
  }
}
