import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../player/data/background_audio_service.dart';
import '../domain/equalizer_engine.dart';
import '../domain/equalizer_models.dart';

/// Real Android DSP equalizer backend attached to SonicFlow's single
/// [AudioPlayer] without creating any second audio engine.
///
/// Strategy:
/// 1. On Android 9+ (API 28+), attaches native `DynamicsProcessing` (10 real
///    independent EQ bands + real positive/negative Preamp + safety limiter)
///    directly to ExoPlayer's live `audioSessionId`.
/// 2. If `DynamicsProcessing` is unavailable (API < 28 or restricted ROM),
///    automatically falls back to `just_audio`'s native [AndroidEqualizer]
///    (real hardware band count) + [AndroidLoudnessEnhancer] (positive preamp)
///    + base volume attenuation (negative preamp).
/// 3. Automatically re-attaches and re-applies active settings whenever
///    `player.androidAudioSessionIdStream` emits a new session (track change,
///    audio output switch, or background/foreground transition).
class AndroidEqualizerAudioBackend implements EqualizerAudioBackend {
  AndroidEqualizerAudioBackend({
    required this.player,
    this.audioHandler,
    this.androidEqualizer,
    this.androidLoudnessEnhancer,
  }) {
    if (kIsWeb || !Platform.isAndroid) {
      _currentInfo = const EqualizerHardwareInfo.unsupported(
        'Donanım ekolayzeri yalnızca Android cihazlarda desteklenir.',
      );
      return;
    }

    _currentInfo = const EqualizerHardwareInfo(
      isSupported: true,
      backendKind: EqualizerBackendKind.dynamicsProcessing10Band,
      centerFrequenciesHz: EqualizerHardwareInfo.canonical10BandFrequencies,
      minDecibels: -15.0,
      maxDecibels: 15.0,
      isSessionAttached: false,
    );

    unawaited(_probeInitialCapability());
    _sessionSub = player.androidAudioSessionIdStream.listen(
      (sessionId) => unawaited(_onAudioSessionChanged(sessionId)),
    );

    final existingSessionId = player.androidAudioSessionId;
    if (existingSessionId != null && existingSessionId > 0) {
      unawaited(_onAudioSessionChanged(existingSessionId));
    }
  }

  static const MethodChannel _channel = MethodChannel(
    'com.example.ses/equalizer',
  );

  final AudioPlayer player;
  final SonicFlowAudioHandler? audioHandler;
  final AndroidEqualizer? androidEqualizer;
  final AndroidLoudnessEnhancer? androidLoudnessEnhancer;

  final StreamController<EqualizerHardwareInfo> _infoController =
      StreamController<EqualizerHardwareInfo>.broadcast();
  StreamSubscription<int?>? _sessionSub;

  EqualizerHardwareInfo _currentInfo = const EqualizerHardwareInfo.unsupported();
  AndroidEqualizerParameters? _fallbackParams;
  int? _lastAttachedSessionId;
  bool _lastEnabled = false;
  List<double> _lastEffectiveGains = const [];
  double _lastPreampDb = 0.0;
  bool _disposed = false;

  @override
  EqualizerHardwareInfo get currentHardwareInfo => _currentInfo;

  @override
  Stream<EqualizerHardwareInfo> get hardwareInfoStream =>
      _infoController.stream;

  Future<void> _probeInitialCapability() async {
    try {
      final hasDp = await _channel.invokeMethod<bool>(
        'isDynamicsProcessingAvailable',
      );
      if (_disposed || _currentInfo.isSessionAttached) return;
      if (hasDp == false) {
        _emitInfo(
          const EqualizerHardwareInfo(
            isSupported: true,
            backendKind: EqualizerBackendKind.androidEqualizerNative,
            centerFrequenciesHz: EqualizerHardwareInfo.fallback5BandFrequencies,
            minDecibels: -15.0,
            maxDecibels: 15.0,
            isSessionAttached: false,
          ),
        );
      }
    } catch (_) {
      // Method channel unavailable (e.g. unit test environment); keep safe defaults.
    }
  }

  Future<void> _onAudioSessionChanged(int? sessionId) async {
    if (_disposed || sessionId == null || sessionId <= 0) return;
    if (_lastAttachedSessionId == sessionId && _currentInfo.isSessionAttached) {
      await _reapplyCached();
      return;
    }
    _lastAttachedSessionId = sessionId;

    // 1. Prefer real 10-band DynamicsProcessing on Android 9+ (API 28+).
    try {
      final attached = await _channel.invokeMethod<bool>(
        'attachSession',
        {'audioSessionId': sessionId},
      );
      if (_disposed) return;

      if (attached == true) {
        // Ensure fallback effects are bypassed so audio is never double-processed.
        await _disableFallbackEffects();
        _emitInfo(
          const EqualizerHardwareInfo(
            isSupported: true,
            backendKind: EqualizerBackendKind.dynamicsProcessing10Band,
            centerFrequenciesHz:
                EqualizerHardwareInfo.canonical10BandFrequencies,
            minDecibels: -15.0,
            maxDecibels: 15.0,
            isSessionAttached: true,
          ),
        );
        await _reapplyCached();
        return;
      }
    } catch (error) {
      debugPrint('DynamicsProcessing attach failed, falling back: $error');
    }

    // 2. Fallback to just_audio's native AndroidEqualizer + AndroidLoudnessEnhancer.
    final eq = androidEqualizer;
    if (eq == null) {
      _emitInfo(const EqualizerHardwareInfo.unsupported());
      return;
    }

    try {
      final params = await eq.parameters.timeout(const Duration(seconds: 3));
      if (_disposed) return;

      if (params.bands.isEmpty) {
        _emitInfo(
          const EqualizerHardwareInfo.unsupported(
            'Bu cihazda kullanılabilir ekolayzer bandı bulunamadı.',
          ),
        );
        return;
      }

      _fallbackParams = params;
      final realFreqs = params.bands
          .map((band) => band.centerFrequency)
          .toList(growable: false);
      _emitInfo(
        EqualizerHardwareInfo(
          isSupported: true,
          backendKind: EqualizerBackendKind.androidEqualizerNative,
          centerFrequenciesHz: realFreqs,
          minDecibels: params.minDecibels,
          maxDecibels: params.maxDecibels,
          isSessionAttached: true,
        ),
      );
      await _reapplyCached();
    } catch (error) {
      debugPrint('AndroidEqualizer fallback failed: $error');
      _emitInfo(
        const EqualizerHardwareInfo.unsupported(
          'Cihaz ekolayzer servisi başlatılamadı.',
        ),
      );
    }
  }

  @override
  Future<void> applyParameters({
    required bool enabled,
    required List<double> effectiveBandGainsDb,
    required double preampDb,
  }) async {
    _lastEnabled = enabled;
    _lastEffectiveGains = List<double>.unmodifiable(effectiveBandGainsDb);
    _lastPreampDb = preampDb;

    if (_disposed || !_currentInfo.isSupported || !_currentInfo.isSessionAttached) {
      return;
    }

    await _reapplyCached();
  }

  Future<void> _reapplyCached() async {
    if (_disposed || !_currentInfo.isSupported || !_currentInfo.isSessionAttached) {
      return;
    }

    switch (_currentInfo.backendKind) {
      case EqualizerBackendKind.dynamicsProcessing10Band:
        try {
          await _channel.invokeMethod<bool>('applyParameters', {
            'enabled': _lastEnabled,
            'gains': _lastEffectiveGains,
            'preampDb': _lastPreampDb,
          });
        } catch (error) {
          debugPrint('DynamicsProcessing applyParameters failed: $error');
        }
        return;

      case EqualizerBackendKind.androidEqualizerNative:
        final eq = androidEqualizer;
        final params = _fallbackParams;
        if (eq == null || params == null) return;
        try {
          await eq.setEnabled(_lastEnabled);
          if (_lastEnabled) {
            for (var i = 0; i < params.bands.length; i++) {
              final gain = i < _lastEffectiveGains.length
                  ? _lastEffectiveGains[i]
                      .clamp(params.minDecibels, params.maxDecibels)
                  : 0.0;
              await params.bands[i].setGain(gain);
            }
          }

          // Preamp on fallback backend:
          // - Positive dB (>= 0): real AndroidLoudnessEnhancer targetGain.
          // - Negative dB (< 0): base volume attenuation (10^(dB/20)).
          final loudness = androidLoudnessEnhancer;
          if (!_lastEnabled) {
            await loudness?.setEnabled(false);
            await _setBaseVolume(1.0);
          } else if (_lastPreampDb > 0.05) {
            await _setBaseVolume(1.0);
            if (loudness != null) {
              await loudness.setEnabled(true);
              await loudness.setTargetGain(_lastPreampDb.clamp(0.0, 12.0));
            }
          } else if (_lastPreampDb < -0.05) {
            await loudness?.setEnabled(false);
            final linearGain = math.pow(10.0, _lastPreampDb / 20.0).toDouble();
            await _setBaseVolume(linearGain.clamp(0.15, 1.0));
          } else {
            await loudness?.setEnabled(false);
            await _setBaseVolume(1.0);
          }
        } catch (error) {
          debugPrint('AndroidEqualizer applyParameters failed: $error');
        }
        return;

      case EqualizerBackendKind.unsupported:
        return;
    }
  }

  Future<void> _setBaseVolume(double volume) async {
    final handler = audioHandler;
    if (handler != null) {
      await handler.setBaseVolume(volume);
    } else {
      await player.setVolume(volume);
    }
  }

  Future<void> _disableFallbackEffects() async {
    try {
      await androidEqualizer?.setEnabled(false);
      await androidLoudnessEnhancer?.setEnabled(false);
      await _setBaseVolume(1.0);
    } catch (_) {}
  }

  void _emitInfo(EqualizerHardwareInfo info) {
    _currentInfo = info;
    if (!_disposed && !_infoController.isClosed) {
      _infoController.add(info);
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _sessionSub?.cancel();
    await _infoController.close();
  }
}
