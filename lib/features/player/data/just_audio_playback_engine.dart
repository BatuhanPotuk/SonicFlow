import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/audio_playback_engine.dart';

/// Concrete [AudioPlaybackEngine] powered by a single `just_audio` [AudioPlayer].
class JustAudioPlaybackEngine implements AudioPlaybackEngine {
  JustAudioPlaybackEngine({AudioPlayer? audioPlayer})
      : _player = audioPlayer ?? AudioPlayer() {
    _stateSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        if (!_completedController.isClosed) {
          _completedController.add(null);
        }
      }
    });
  }

  final AudioPlayer _player;
  final StreamController<void> _completedController =
      StreamController<void>.broadcast();
  StreamSubscription<PlayerState>? _stateSub;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<bool> get playingStream => _player.playingStream;

  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Future<Duration?> loadFile(String filePath) async {
    if (kIsWeb) {
      throw const AudioPlaybackException(
        'Yerel MP3 oynatma yalnızca Android/yerel cihazlarda desteklenir.',
      );
    }

    try {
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
      await _player.play();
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
      await _player.pause();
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
      await _player.stop();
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
      await _player.seek(position);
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
    await _player.dispose();
  }
}
