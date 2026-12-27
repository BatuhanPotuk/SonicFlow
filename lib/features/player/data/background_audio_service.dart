import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/theme/app_colors.dart';

/// Android/iOS background audio handler backed by a single `just_audio`
/// [AudioPlayer] and managed by `audio_service`.
///
/// Day 8: foreground mediaPlayback service, audio focus, interruption &
/// headphone-unplug handling.
/// Day 9: interactive notification panel controls (Play / Pause / Next /
/// Previous / Stop / Seek) synced bidirectionally with [PlayerController].
/// Day 10: will attach lock-screen album artwork metadata (`artUri`) on top.
class SonicFlowAudioHandler extends BaseAudioHandler {
  SonicFlowAudioHandler({AudioPlayer? audioPlayer})
      : _player = audioPlayer ??
            AudioPlayer(
              handleInterruptions: false,
              androidApplyAudioAttributes: true,
            ) {
    _playbackEventSub = _player.playbackEventStream.listen(_broadcastState);
    _playingSub = _player.playingStream.listen((_) {
      _broadcastState(_player.playbackEvent);
    });
  }

  static const double _duckVolume = 0.3;

  final AudioPlayer _player;
  final StreamController<void> _skipNextController =
      StreamController<void>.broadcast();
  final StreamController<void> _skipPreviousController =
      StreamController<void>.broadcast();
  final StreamController<void> _externalStopController =
      StreamController<void>.broadcast();

  AudioSession? _audioSession;
  StreamSubscription<PlaybackEvent>? _playbackEventSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  bool _resumeAfterInterruption = false;
  bool _canSkipPrevious = false;
  bool _canSkipNext = false;
  bool _suppressNextStopBroadcast = false;

  AudioPlayer get player => _player;

  /// Emits whenever Next is pressed from the notification or media buttons.
  Stream<void> get skipToNextStream => _skipNextController.stream;

  /// Emits whenever Previous is pressed from the notification or media buttons.
  Stream<void> get skipToPreviousStream => _skipPreviousController.stream;

  /// Emits whenever Stop is pressed externally from the notification panel.
  Stream<void> get externalStopStream => _externalStopController.stream;

  /// Updates whether Previous / Next buttons should appear in the notification.
  void updateTransportCapabilities({
    required bool canSkipPrevious,
    required bool canSkipNext,
  }) {
    if (_canSkipPrevious == canSkipPrevious && _canSkipNext == canSkipNext) {
      return;
    }
    _canSkipPrevious = canSkipPrevious;
    _canSkipNext = canSkipNext;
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

  /// Loads a local MP3 file and publishes track metadata to the media session
  /// so the Android notification displays the current song title and artist.
  Future<Duration?> loadAudioFile(
    String filePath, {
    String? trackId,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
  }) async {
    final decodedDuration = await _player.setFilePath(filePath);
    mediaItem.add(
      MediaItem(
        id: trackId ?? filePath,
        title: (title != null && title.trim().isNotEmpty) ? title : 'SonicFlow',
        artist: artist,
        album: album,
        duration: decodedDuration ?? duration,
      ),
    );
    _broadcastState(_player.playbackEvent);
    return decodedDuration;
  }

  @override
  Future<void> play() async {
    await BackgroundAudioService.ensureNotificationPermission();
    _resumeAfterInterruption = false;
    await _player.setVolume(1.0);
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
          unawaited(_player.setVolume(_duckVolume));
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
        unawaited(_player.setVolume(1.0));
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
      ),
    );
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
      'Bildirim paneli müzik oynatma ve kontrol servisi';
  static const MethodChannel _notificationChannel = MethodChannel(
    'com.example.ses/notifications',
  );

  static SonicFlowAudioHandler? _instance;
  static bool _permissionPrompted = false;

  static SonicFlowAudioHandler? get instance => _instance;

  /// Requests Android 13+ `POST_NOTIFICATIONS` permission at most once per
  /// session so playback notifications appear cleanly on modern Android phones.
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
          notificationColor: AppColors.primary,
          androidNotificationClickStartsActivity: true,
          // Keep foreground service alive across track transitions and pauses
          // to avoid Android 12–17 background foreground-start restrictions.
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: false,
        ),
      );
      await handler.configureAudioSession();
      _instance = handler;
      return handler;
    } catch (error) {
      debugPrint('BackgroundAudioService.init failed: $error');
      return null;
    }
  }
}
