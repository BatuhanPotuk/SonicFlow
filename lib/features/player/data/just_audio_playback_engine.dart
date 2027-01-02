import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/audio_playback_engine.dart';
import '../domain/playback_state.dart';
import 'background_audio_service.dart';

/// Concrete [AudioPlaybackEngine] powered by `just_audio` and backed by
/// [SonicFlowAudioHandler] on Android/iOS for background playback and
/// interactive notification media controls.
class JustAudioPlaybackEngine implements AudioPlaybackEngine {
  factory JustAudioPlaybackEngine({
    AudioPlayer? audioPlayer,
    SonicFlowAudioHandler? audioHandler,
  }) {
    final resolvedHandler = audioHandler ??
        (audioPlayer == null ? BackgroundAudioService.instance : null);
    final ownsPlayer = audioPlayer == null &&
        audioHandler == null &&
        BackgroundAudioService.instance == null;

    AndroidEqualizer? equalizer;
    AndroidLoudnessEnhancer? loudnessEnhancer;
    AudioPlayer resolvedPlayer;

    if (audioPlayer != null) {
      resolvedPlayer = audioPlayer;
    } else if (resolvedHandler != null) {
      resolvedPlayer = resolvedHandler.player;
      equalizer = resolvedHandler.androidEqualizer;
      loudnessEnhancer = resolvedHandler.androidLoudnessEnhancer;
    } else {
      equalizer = AndroidEqualizer();
      loudnessEnhancer = AndroidLoudnessEnhancer();
      resolvedPlayer = AudioPlayer(
        audioPipeline: AudioPipeline(
          androidAudioEffects: [equalizer, loudnessEnhancer],
        ),
      );
    }

    return JustAudioPlaybackEngine._internal(
      resolvedHandler,
      ownsPlayer,
      resolvedPlayer,
      androidEqualizer: equalizer,
      androidLoudnessEnhancer: loudnessEnhancer,
    );
  }

  JustAudioPlaybackEngine._internal(
    this._audioHandler,
    this._ownsPlayer,
    this._player, {
    required this.androidEqualizer,
    required this.androidLoudnessEnhancer,
  }) {
    _stateSub = _player.playerStateStream.listen((state) {
      final isCompleted = state.processingState == ProcessingState.completed;
      if (isCompleted && !_wasCompleted) {
        if (!_completedController.isClosed) {
          _completedController.add(null);
        }
      }
      _wasCompleted = isCompleted;
    });
  }

  final SonicFlowAudioHandler? _audioHandler;
  final bool _ownsPlayer;
  final AudioPlayer _player;

  /// Exposes the single shared [AudioPlayer] and its native Android audio
  /// effects so the equalizer binds to the exact same audio session.
  AudioPlayer get player => _player;
  SonicFlowAudioHandler? get audioHandler => _audioHandler;
  final AndroidEqualizer? androidEqualizer;
  final AndroidLoudnessEnhancer? androidLoudnessEnhancer;
  final StreamController<void> _completedController =
      StreamController<void>.broadcast();
  StreamSubscription<PlayerState>? _stateSub;
  bool _wasCompleted = false;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<bool> get playingStream => _player.playingStream;

  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Stream<void> get skipToNextStream =>
      _audioHandler?.skipToNextStream ?? const Stream<void>.empty();

  @override
  Stream<void> get skipToPreviousStream =>
      _audioHandler?.skipToPreviousStream ?? const Stream<void>.empty();

  @override
  Stream<void> get externalStopStream =>
      _audioHandler?.externalStopStream ?? const Stream<void>.empty();

  @override
  void updateTransportCapabilities({
    required bool canSkipPrevious,
    required bool canSkipNext,
    bool isShuffleEnabled = false,
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
  }) {
    _audioHandler?.updateTransportCapabilities(
      canSkipPrevious: canSkipPrevious,
      canSkipNext: canSkipNext,
      isShuffleEnabled: isShuffleEnabled,
      repeatMode: repeatMode,
    );
  }

  @override
  Future<void> setRepeatMode(PlaybackRepeatMode mode) async {
    try {
      final handler = _audioHandler;
      if (handler != null) {
        await handler.setRepeatModeState(mode);
      } else {
        await _player.setLoopMode(
          mode == PlaybackRepeatMode.one ? LoopMode.one : LoopMode.off,
        );
      }
    } catch (error) {
      debugPrint('JustAudioPlaybackEngine.setRepeatMode failed: $error');
    }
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
    if (kIsWeb) {
      throw const AudioPlaybackException(
        'Yerel MP3 oynatma yalnızca Android/yerel cihazlarda desteklenir.',
      );
    }

    try {
      _wasCompleted = false;
      final handler = _audioHandler;
      if (handler != null) {
        return await handler.loadAudioFile(
          filePath,
          trackId: trackId,
          title: title,
          artist: artist,
          album: album,
          duration: duration,
          coverPath: coverPath,
          coverAsset: coverAsset,
        );
      }
      return await _player.setFilePath(filePath);
    } on PlayerException catch (error) {
      throw AudioPlaybackException(
        'Ses dosyası çalınamadı. Dosya bozuk veya desteklenmiyor olabilir.',
        cause: error,
      );
    } on PlayerInterruptedException catch (error) {
      throw AudioPlaybackException(
        'Ses dosyası yüklenirken kesintiye uğradı.',
        cause: error,
      );
    } catch (error) {
      throw AudioPlaybackException(
        'Ses dosyası yüklenirken beklenmeyen bir hata oluştu.',
        cause: error,
      );
    }
  }

  @override
  Future<void> play() async {
    try {
      final handler = _audioHandler;
      if (handler != null) {
        await handler.play();
      } else {
        await _player.play();
      }
    } catch (error) {
      throw AudioPlaybackException(
        'Müzik başlatılamadı.',
        cause: error,
      );
    }
  }

  @override
  Future<void> pause() async {
    try {
      final handler = _audioHandler;
      if (handler != null) {
        await handler.pause();
      } else {
        await _player.pause();
      }
    } catch (error) {
      throw AudioPlaybackException(
        'Müzik duraklatılamadı.',
        cause: error,
      );
    }
  }

  @override
  Future<void> stop() async {
    try {
      final handler = _audioHandler;
      if (handler != null) {
        await handler.stopFromApp();
      } else {
        await _player.stop();
      }
    } catch (error) {
      throw AudioPlaybackException(
        'Oynatma durdurulamadı.',
        cause: error,
      );
    }
  }

  @override
  Future<void> seek(Duration position) async {
    try {
      final handler = _audioHandler;
      if (handler != null) {
        await handler.seek(position);
      } else {
        await _player.seek(position);
      }
    } catch (error) {
      throw AudioPlaybackException(
        'Şarkı konumu değiştirilemedi.',
        cause: error,
      );
    }
  }

  @override
  Future<void> dispose() async {
    await _stateSub?.cancel();
    await _completedController.close();
    if (_ownsPlayer) {
      await _player.dispose();
    }
  }
}
