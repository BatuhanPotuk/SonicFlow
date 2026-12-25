import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Android/iOS background audio handler backed by a single `just_audio`
/// [AudioPlayer] and managed by `audio_service`.
///
/// Day 8 scope: keeps playback alive when the app is backgrounded or the screen
/// turns off via an Android `mediaPlayback` foreground service, configures
/// music audio focus, and pauses automatically on headphone disconnect or
/// competing audio interruptions.
///
/// Day 9 will attach notification media action controls (Play/Pause/Next/Prev),
/// and Day 10 will attach lock-screen album artwork metadata on top of this
/// same handler.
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
  AudioSession? _audioSession;
  StreamSubscription<PlaybackEvent>? _playbackEventSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  bool _resumeAfterInterruption = false;

  AudioPlayer get player => _player;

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

  /// Loads a local MP3 file and publishes minimal track info to the foreground
  /// media session so Android recognizes active media playback.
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

  @override
  Future<void> stop() async {
    _resumeAfterInterruption = false;
    await _player.stop();
    await _audioSession?.setActive(false);
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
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
    playbackState.add(
      playbackState.value.copyWith(
        // Day 9 will populate interactive notification controls here.
        controls: const [],
        systemActions: const {},
        processingState: _mapProcessingState(_player.processingState),
        playing: _player.playing,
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
    await _audioSession?.setActive(false);
    await _player.dispose();
  }
}

/// Initializes the single app-wide [SonicFlowAudioHandler] on mobile platforms.
abstract final class BackgroundAudioService {
  static const String _androidChannelId = 'com.example.ses.channel.audio';
  static const String _androidChannelName = 'SonicFlow Arka Plan Oynatma';

  static SonicFlowAudioHandler? _instance;

  static SonicFlowAudioHandler? get instance => _instance;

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
