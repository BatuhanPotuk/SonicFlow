import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/equalizer_engine.dart';
import '../domain/equalizer_models.dart';
import '../domain/equalizer_repository.dart';

/// Centralized controller for SonicFlow's real audio Equalizer.
///
/// Coordinates:
/// - Live Android DSP parameters via [EqualizerAudioBackend] (throttled during
///   continuous drags so native calls never flood the audio thread).
/// - Automatic re-application whenever the audio session attaches or changes.
/// - SQLite persistence of enabled state, active preset, band gains, Bass/Treble,
///   Preamp, and user-saved custom presets via [EqualizerRepository].
class EqualizerController extends ChangeNotifier {
  EqualizerController({
    required this.repository,
    required this.backend,
    this.nativeThrottleDuration = const Duration(milliseconds: 40),
  }) {
    _state = _buildInitialState(backend.currentHardwareInfo);
    _hardwareSub = backend.hardwareInfoStream.listen(_onHardwareInfoChanged);
  }

  final EqualizerRepository repository;
  final EqualizerAudioBackend backend;
  final Duration nativeThrottleDuration;

  late EqualizerState _state;
  StreamSubscription<EqualizerHardwareInfo>? _hardwareSub;
  Timer? _nativeThrottleTimer;
  bool _hasPendingNativeApply = false;
  DateTime? _lastNativeApplyAt;
  bool _loaded = false;
  bool _disposed = false;

  EqualizerState get state => _state;
  bool get isSupported => _state.isSupported;
  bool get isEnabled => _state.isEnabled;
  String? get errorMessage => _state.errorMessage;

  /// Loads persisted settings and user presets from SQLite and applies them to
  /// the live audio backend once ready.
  Future<void> load() async {
    if (_disposed) return;
    _state = _state.copyWith(isLoading: true, clearError: true);
    _notifySafely();

    try {
      final results = await Future.wait<Object?>([
        repository.loadSettings(),
        repository.getCustomPresets(),
      ]);
      if (_disposed) return;

      final saved = results[0] as PersistedEqualizerSettings?;
      final customPresets = results[1] as List<EqualizerPreset>;

      final hw = backend.currentHardwareInfo;
      if (saved != null) {
        final mappedGains = BuiltInEqualizerPresets.mapGainsToFrequencies(
          sourceGains: saved.bandGains,
          targetFrequenciesHz: hw.centerFrequenciesHz,
          minDb: hw.minDecibels,
          maxDb: hw.maxDecibels,
        );
        final bands = _buildBands(hw.centerFrequenciesHz, mappedGains);
        _state = _state.copyWith(
          isSupported: hw.isSupported,
          isSessionAttached: hw.isSessionAttached,
          backendKind: hw.backendKind,
          unsupportedReason: hw.unsupportedReason,
          clearUnsupportedReason: hw.unsupportedReason == null,
          minDecibels: hw.minDecibels,
          maxDecibels: hw.maxDecibels,
          isEnabled: hw.isSupported ? saved.isEnabled : false,
          activePresetId: saved.activePresetId,
          bands: bands,
          bassBoost: saved.bassBoost.clamp(0.0, 100.0),
          trebleBoost: saved.trebleBoost.clamp(0.0, 100.0),
          preampDb: saved.preampDb.clamp(
            BuiltInEqualizerPresets.minPreampDb,
            BuiltInEqualizerPresets.maxPreampDb,
          ),
          customPresets: List.unmodifiable(customPresets),
          isLoading: false,
          clearError: true,
        );
      } else {
        _state = _state.copyWith(
          customPresets: List.unmodifiable(customPresets),
          isLoading: false,
          clearError: true,
        );
      }

      _loaded = true;
      _notifySafely();
      await _applyNativeNow();
    } on AppException catch (error) {
      _state = _state.copyWith(isLoading: false, errorMessage: error.message);
      _notifySafely();
    } catch (_) {
      _state = _state.copyWith(
        isLoading: false,
        errorMessage: 'Ekolayzer ayarları yüklenirken bir hata oluştu.',
      );
      _notifySafely();
    }
  }

  /// Toggles the equalizer on or off. Turning off immediately bypasses all DSP
  /// effects so playback returns to the unmodified original audio.
  Future<void> setEnabled(bool enabled) async {
    if (!_state.isSupported) return;
    if (_state.isEnabled == enabled) return;

    _state = _state.copyWith(isEnabled: enabled, clearError: true);
    _notifySafely();
    await _applyNativeNow();
    await _persistSettings();
  }

  /// Applies a built-in or user-saved preset clamped to the device's real dB range.
  Future<void> selectPreset(String presetId) async {
    if (!_state.isSupported) return;

    EqualizerPreset? target = BuiltInEqualizerPresets.byId(presetId);
    if (target == null) {
      for (final preset in _state.customPresets) {
        if (preset.id == presetId) {
          target = preset;
          break;
        }
      }
    }
    if (target == null) return;

    final frequencies = _state.bands
        .map((band) => band.centerFrequencyHz)
        .toList(growable: false);
    final mapped = BuiltInEqualizerPresets.mapGainsToFrequencies(
      sourceGains: target.bandGains,
      targetFrequenciesHz: frequencies,
      minDb: _state.minDecibels,
      maxDb: _state.maxDecibels,
    );

    _state = _state.copyWith(
      activePresetId: target.id,
      bands: _buildBands(frequencies, mapped),
      bassBoost: target.bassBoost.clamp(0.0, 100.0),
      trebleBoost: target.trebleBoost.clamp(0.0, 100.0),
      preampDb: target.preampDb.clamp(
        BuiltInEqualizerPresets.minPreampDb,
        BuiltInEqualizerPresets.maxPreampDb,
      ),
      clearError: true,
    );
    _notifySafely();
    await _applyNativeNow();
    await _persistSettings();
  }

  /// Adjusts a single frequency band gain in dB and automatically switches the
  /// active preset label to `"Özel"`.
  void setBandGain(int index, double gainDb, {bool commit = false}) {
    if (!_state.isSupported || !_state.isEnabled) return;
    if (index < 0 || index >= _state.bands.length) return;

    final clamped = ((gainDb * 10).round() / 10.0).clamp(
      _state.minDecibels,
      _state.maxDecibels,
    );
    if ((_state.bands[index].gainDb - clamped).abs() < 0.001 &&
        _state.activePresetId == BuiltInEqualizerPresets.customPresetId &&
        !commit) {
      return;
    }

    final updated = List<EqualizerBand>.of(_state.bands);
    updated[index] = updated[index].copyWith(gainDb: clamped);

    _state = _state.copyWith(
      bands: List.unmodifiable(updated),
      activePresetId: BuiltInEqualizerPresets.customPresetId,
      clearError: true,
    );
    _notifySafely();

    if (commit) {
      unawaited(commitPendingChanges());
    } else {
      _scheduleThrottledNativeApply();
    }
  }

  /// Adjusts Bass Boost (`0..100%`) applied via low-frequency EQ bands.
  void setBassBoost(double percent, {bool commit = false}) {
    if (!_state.isSupported || !_state.isEnabled) return;
    final clamped = percent.roundToDouble().clamp(0.0, 100.0);
    if ((_state.bassBoost - clamped).abs() < 0.01 &&
        _state.activePresetId == BuiltInEqualizerPresets.customPresetId &&
        !commit) {
      return;
    }

    _state = _state.copyWith(
      bassBoost: clamped,
      activePresetId: BuiltInEqualizerPresets.customPresetId,
      clearError: true,
    );
    _notifySafely();

    if (commit) {
      unawaited(commitPendingChanges());
    } else {
      _scheduleThrottledNativeApply();
    }
  }

  /// Adjusts Treble Boost (`0..100%`) applied via high-frequency EQ bands.
  void setTrebleBoost(double percent, {bool commit = false}) {
    if (!_state.isSupported || !_state.isEnabled) return;
    final clamped = percent.roundToDouble().clamp(0.0, 100.0);
    if ((_state.trebleBoost - clamped).abs() < 0.01 &&
        _state.activePresetId == BuiltInEqualizerPresets.customPresetId &&
        !commit) {
      return;
    }

    _state = _state.copyWith(
      trebleBoost: clamped,
      activePresetId: BuiltInEqualizerPresets.customPresetId,
      clearError: true,
    );
    _notifySafely();

    if (commit) {
      unawaited(commitPendingChanges());
    } else {
      _scheduleThrottledNativeApply();
    }
  }

  /// Adjusts Preamp gain (`-12.0..+12.0 dB`).
  void setPreampDb(double db, {bool commit = false}) {
    if (!_state.isSupported || !_state.isEnabled) return;
    final clamped = ((db * 10).round() / 10.0).clamp(
      BuiltInEqualizerPresets.minPreampDb,
      BuiltInEqualizerPresets.maxPreampDb,
    );
    if ((_state.preampDb - clamped).abs() < 0.001 &&
        _state.activePresetId == BuiltInEqualizerPresets.customPresetId &&
        !commit) {
      return;
    }

    _state = _state.copyWith(
      preampDb: clamped,
      activePresetId: BuiltInEqualizerPresets.customPresetId,
      clearError: true,
    );
    _notifySafely();

    if (commit) {
      unawaited(commitPendingChanges());
    } else {
      _scheduleThrottledNativeApply();
    }
  }

  /// Flushes any throttled native DSP update and persists current values to SQLite.
  Future<void> commitPendingChanges() async {
    _nativeThrottleTimer?.cancel();
    _nativeThrottleTimer = null;
    _hasPendingNativeApply = false;
    await _applyNativeNow();
    await _persistSettings();
  }

  /// Resets all bands to `0 dB`, Bass/Treble to `0%`, Preamp to `0 dB`, and
  /// active preset to `Normal`.
  Future<void> reset() async {
    if (!_state.isSupported) return;
    final frequencies = _state.bands
        .map((band) => band.centerFrequencyHz)
        .toList(growable: false);
    _state = _state.copyWith(
      activePresetId: BuiltInEqualizerPresets.normalPresetId,
      bands: _buildBands(
        frequencies,
        List<double>.filled(frequencies.length, 0.0),
      ),
      bassBoost: 0.0,
      trebleBoost: 0.0,
      preampDb: 0.0,
      clearError: true,
    );
    _notifySafely();
    await _applyNativeNow();
    await _persistSettings();
  }

  /// Saves the current band, Bass, Treble, and Preamp configuration as a named
  /// user preset in SQLite and marks it active.
  Future<EqualizerPreset?> saveCustomPreset(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      _state = _state.copyWith(
        errorMessage: 'Lütfen geçerli bir profil adı girin.',
      );
      _notifySafely();
      return null;
    }

    try {
      final created = await repository.saveCustomPreset(
        name: trimmed,
        bandGains: _state.bands.map((b) => b.gainDb).toList(growable: false),
        bassBoost: _state.bassBoost,
        trebleBoost: _state.trebleBoost,
        preampDb: _state.preampDb,
      );
      if (_disposed) return created;

      _state = _state.copyWith(
        customPresets: List.unmodifiable([created, ..._state.customPresets]),
        activePresetId: created.id,
        clearError: true,
      );
      _notifySafely();
      await _persistSettings();
      return created;
    } on AppException catch (error) {
      _state = _state.copyWith(errorMessage: error.message);
      _notifySafely();
      return null;
    } catch (_) {
      _state = _state.copyWith(errorMessage: 'Profil kaydedilemedi.');
      _notifySafely();
      return null;
    }
  }

  /// Deletes a user-created preset from SQLite. If currently selected, retains
  /// the active sound parameters under `"Özel"` so playback stays smooth.
  Future<bool> deleteCustomPreset(String presetId) async {
    try {
      await repository.deleteCustomPreset(presetId);
      if (_disposed) return true;

      final remaining = _state.customPresets
          .where((preset) => preset.id != presetId)
          .toList(growable: false);
      final nextActiveId = _state.activePresetId == presetId
          ? BuiltInEqualizerPresets.customPresetId
          : _state.activePresetId;

      _state = _state.copyWith(
        customPresets: List.unmodifiable(remaining),
        activePresetId: nextActiveId,
        clearError: true,
      );
      _notifySafely();
      await _persistSettings();
      return true;
    } on AppException catch (error) {
      _state = _state.copyWith(errorMessage: error.message);
      _notifySafely();
      return false;
    } catch (_) {
      _state = _state.copyWith(errorMessage: 'Profil silinemedi.');
      _notifySafely();
      return false;
    }
  }

  void clearError() {
    if (_state.errorMessage == null) return;
    _state = _state.copyWith(clearError: true);
    _notifySafely();
  }

  /// Computes the final per-band dB gains including Bass/Treble offsets.
  List<double> computeEffectiveBandGains() {
    return BuiltInEqualizerPresets.computeEffectiveBandGains(
      bands: _state.bands,
      bassBoostPercent: _state.bassBoost,
      trebleBoostPercent: _state.trebleBoost,
      minDb: _state.minDecibels,
      maxDb: _state.maxDecibels,
    );
  }

  void _onHardwareInfoChanged(EqualizerHardwareInfo hw) {
    if (_disposed) return;

    final currentGains = _state.bands
        .map((band) => band.gainDb)
        .toList(growable: false);
    final mappedGains = BuiltInEqualizerPresets.mapGainsToFrequencies(
      sourceGains: currentGains,
      targetFrequenciesHz: hw.centerFrequenciesHz,
      minDb: hw.minDecibels,
      maxDb: hw.maxDecibels,
    );

    _state = _state.copyWith(
      isSupported: hw.isSupported,
      isSessionAttached: hw.isSessionAttached,
      backendKind: hw.backendKind,
      unsupportedReason: hw.unsupportedReason,
      clearUnsupportedReason: hw.unsupportedReason == null,
      isEnabled: hw.isSupported ? _state.isEnabled : false,
      minDecibels: hw.minDecibels,
      maxDecibels: hw.maxDecibels,
      bands: _buildBands(hw.centerFrequenciesHz, mappedGains),
    );
    _notifySafely();

    if (hw.isSupported && hw.isSessionAttached) {
      unawaited(_applyNativeNow());
    }
  }

  void _scheduleThrottledNativeApply() {
    final now = DateTime.now();
    final last = _lastNativeApplyAt;
    if (nativeThrottleDuration == Duration.zero ||
        last == null ||
        now.difference(last) >= nativeThrottleDuration) {
      _hasPendingNativeApply = false;
      _nativeThrottleTimer?.cancel();
      _nativeThrottleTimer = null;
      unawaited(_applyNativeNow());
      return;
    }

    _hasPendingNativeApply = true;
    _nativeThrottleTimer ??= Timer(nativeThrottleDuration, () {
      _nativeThrottleTimer = null;
      if (_hasPendingNativeApply && !_disposed) {
        _hasPendingNativeApply = false;
        unawaited(_applyNativeNow());
      }
    });
  }

  Future<void> _applyNativeNow() async {
    if (_disposed || !_state.isSupported) return;
    _lastNativeApplyAt = DateTime.now();
    try {
      await backend.applyParameters(
        enabled: _state.isEnabled,
        effectiveBandGainsDb: computeEffectiveBandGains(),
        preampDb: _state.preampDb,
      );
    } catch (_) {
      // Keep UI responsive even if a transient native audiofx call fails.
    }
  }

  Future<void> _persistSettings() async {
    if (_disposed || !_loaded) return;
    try {
      await repository.saveSettings(
        PersistedEqualizerSettings(
          isEnabled: _state.isEnabled,
          activePresetId: _state.activePresetId,
          bandGains: _state.bands.map((b) => b.gainDb).toList(growable: false),
          bassBoost: _state.bassBoost,
          trebleBoost: _state.trebleBoost,
          preampDb: _state.preampDb,
        ),
      );
    } catch (_) {
      // Persistence errors should never interrupt audio playback.
    }
  }

  EqualizerState _buildInitialState(EqualizerHardwareInfo hw) {
    final zeros = List<double>.filled(hw.centerFrequenciesHz.length, 0.0);
    return EqualizerState(
      isSupported: hw.isSupported,
      isSessionAttached: hw.isSessionAttached,
      backendKind: hw.backendKind,
      unsupportedReason: hw.unsupportedReason,
      isEnabled: false,
      minDecibels: hw.minDecibels,
      maxDecibels: hw.maxDecibels,
      bands: _buildBands(hw.centerFrequenciesHz, zeros),
    );
  }

  List<EqualizerBand> _buildBands(
    List<double> frequenciesHz,
    List<double> gainsDb,
  ) {
    return List<EqualizerBand>.generate(
      frequenciesHz.length,
      (i) => EqualizerBand(
        index: i,
        centerFrequencyHz: frequenciesHz[i],
        gainDb: i < gainsDb.length ? gainsDb[i] : 0.0,
      ),
      growable: false,
    );
  }

  void _notifySafely() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _nativeThrottleTimer?.cancel();
    _hardwareSub?.cancel();
    super.dispose();
  }
}
