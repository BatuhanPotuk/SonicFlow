import 'dart:math' as math;

/// Identifies which real DSP backend is currently processing SonicFlow's audio.
enum EqualizerBackendKind {
  /// Android 9+ (API 28+) `android.media.audiofx.DynamicsProcessing` providing
  /// 10 real independent EQ bands plus real positive/negative Preamp input gain.
  dynamicsProcessing10Band,

  /// Standard `just_audio` `AndroidEqualizer` + `AndroidLoudnessEnhancer`
  /// pipeline exposing the device's native hardware band count (typically 5).
  androidEqualizerNative,

  /// Platform or device does not expose an audio equalizer (e.g., desktop/web
  /// or restricted emulator).
  unsupported,
}

/// Immutable description of the active device's equalizer hardware capabilities.
class EqualizerHardwareInfo {
  const EqualizerHardwareInfo({
    required this.isSupported,
    required this.backendKind,
    required this.centerFrequenciesHz,
    this.minDecibels = -15.0,
    this.maxDecibels = 15.0,
    this.isSessionAttached = false,
    this.unsupportedReason,
  });

  /// Canonical 10-band ISO graphic equalizer frequencies (Hz).
  static const List<double> canonical10BandFrequencies = [
    31.0,
    62.0,
    125.0,
    250.0,
    500.0,
    1000.0,
    2000.0,
    4000.0,
    8000.0,
    16000.0,
  ];

  /// Standard 5-band Android fallback frequencies shown before a session attaches.
  static const List<double> fallback5BandFrequencies = [
    60.0,
    230.0,
    910.0,
    3600.0,
    14000.0,
  ];

  const EqualizerHardwareInfo.unsupported([
    String reason =
        'Bu cihaz veya platform donanım ekolayzerini desteklemiyor.',
  ])  : isSupported = false,
        backendKind = EqualizerBackendKind.unsupported,
        centerFrequenciesHz = fallback5BandFrequencies,
        minDecibels = -15.0,
        maxDecibels = 15.0,
        isSessionAttached = false,
        unsupportedReason = reason;

  final bool isSupported;
  final EqualizerBackendKind backendKind;
  final List<double> centerFrequenciesHz;
  final double minDecibels;
  final double maxDecibels;
  final bool isSessionAttached;
  final String? unsupportedReason;

  int get bandCount => centerFrequenciesHz.length;
}

/// A single graphic equalizer frequency band.
class EqualizerBand {
  const EqualizerBand({
    required this.index,
    required this.centerFrequencyHz,
    required this.gainDb,
  });

  final int index;
  final double centerFrequencyHz;
  final double gainDb;

  /// Compact, consistent frequency label (`31`, `62`, `125`, `1k`, `3.6k`, `16k`).
  String get frequencyLabel {
    if (centerFrequencyHz >= 1000) {
      final khz = centerFrequencyHz / 1000.0;
      if ((khz - khz.roundToDouble()).abs() < 0.05) {
        return '${khz.round()}k';
      }
      return '${khz.toStringAsFixed(1)}k';
    }
    return '${centerFrequencyHz.round()}';
  }

  /// Tabular-friendly signed dB string (`+4.0 dB`, `0.0 dB`, `-2.5 dB`).
  String get gainLabel {
    final rounded = (gainDb * 10).round() / 10.0;
    if (rounded.abs() < 0.05) return '0.0 dB';
    final sign = rounded > 0 ? '+' : '';
    return '$sign${rounded.toStringAsFixed(1)} dB';
  }

  EqualizerBand copyWith({
    int? index,
    double? centerFrequencyHz,
    double? gainDb,
  }) {
    return EqualizerBand(
      index: index ?? this.index,
      centerFrequencyHz: centerFrequencyHz ?? this.centerFrequencyHz,
      gainDb: gainDb ?? this.gainDb,
    );
  }
}

/// Built-in or user-saved equalizer profile.
class EqualizerPreset {
  const EqualizerPreset({
    required this.id,
    required this.name,
    required this.bandGains,
    this.bassBoost = 0.0,
    this.trebleBoost = 0.0,
    this.preampDb = 0.0,
    this.isBuiltIn = false,
    this.createdAt,
  });

  final String id;
  final String name;

  /// Band gains in dB. Built-in presets define 10 canonical ISO band gains
  /// (`31..16k Hz`); custom presets store the band gains active when saved.
  final List<double> bandGains;
  final double bassBoost;
  final double trebleBoost;
  final double preampDb;
  final bool isBuiltIn;
  final DateTime? createdAt;
}

/// Persisted snapshot of the user's current equalizer configuration.
class PersistedEqualizerSettings {
  const PersistedEqualizerSettings({
    required this.isEnabled,
    required this.activePresetId,
    required this.bandGains,
    required this.bassBoost,
    required this.trebleBoost,
    required this.preampDb,
  });

  final bool isEnabled;
  final String activePresetId;
  final List<double> bandGains;
  final double bassBoost;
  final double trebleBoost;
  final double preampDb;
}

/// Built-in SonicFlow equalizer presets + mathematically sound frequency mapping
/// & Bass/Treble approximation helpers.
abstract final class BuiltInEqualizerPresets {
  static const String customPresetId = 'custom';
  static const String normalPresetId = 'normal';

  static const double maxBassBoostExtraDb = 6.0;
  static const double maxTrebleBoostExtraDb = 6.0;
  static const double minPreampDb = -12.0;
  static const double maxPreampDb = 12.0;

  static const List<EqualizerPreset> all = [
    EqualizerPreset(
      id: normalPresetId,
      name: 'Normal',
      bandGains: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
      bassBoost: 0.0,
      trebleBoost: 0.0,
      preampDb: 0.0,
      isBuiltIn: true,
    ),
    EqualizerPreset(
      id: 'bass_boost',
      name: 'Bass Boost',
      bandGains: [6.5, 5.5, 4.0, 2.0, 0.5, 0.0, 0.0, 0.5, 1.0, 1.0],
      bassBoost: 35.0,
      trebleBoost: 0.0,
      preampDb: -1.5,
      isBuiltIn: true,
    ),
    EqualizerPreset(
      id: 'rock',
      name: 'Rock',
      bandGains: [4.5, 3.5, 2.0, -1.0, -1.5, 0.5, 2.5, 3.5, 4.5, 4.0],
      bassBoost: 15.0,
      trebleBoost: 15.0,
      preampDb: -1.0,
      isBuiltIn: true,
    ),
    EqualizerPreset(
      id: 'pop',
      name: 'Pop',
      bandGains: [-1.0, 1.5, 3.5, 4.0, 2.0, 0.0, -1.0, 1.0, 2.5, 3.0],
      bassBoost: 10.0,
      trebleBoost: 10.0,
      preampDb: -0.5,
      isBuiltIn: true,
    ),
    EqualizerPreset(
      id: 'classical',
      name: 'Classical',
      bandGains: [4.0, 3.0, 2.0, 1.0, -1.0, -1.0, 0.5, 2.5, 3.5, 4.5],
      bassBoost: 0.0,
      trebleBoost: 10.0,
      preampDb: 0.0,
      isBuiltIn: true,
    ),
    EqualizerPreset(
      id: 'jazz',
      name: 'Jazz',
      bandGains: [3.0, 2.0, 1.5, 2.5, -1.5, -1.5, 0.0, 1.5, 2.5, 3.5],
      bassBoost: 10.0,
      trebleBoost: 5.0,
      preampDb: 0.0,
      isBuiltIn: true,
    ),
    EqualizerPreset(
      id: 'vocal',
      name: 'Vocal',
      bandGains: [-2.5, -2.0, -1.0, 1.5, 3.5, 4.5, 3.5, 1.5, 0.0, -1.5],
      bassBoost: 0.0,
      trebleBoost: 5.0,
      preampDb: 0.0,
      isBuiltIn: true,
    ),
  ];

  static EqualizerPreset? byId(String id) {
    for (final preset in all) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  /// Maps a source gain list (typically 10 canonical bands, or a saved custom
  /// band list) onto [targetFrequenciesHz] via log-frequency interpolation and
  /// clamps every value strictly within `[minDb, maxDb]`.
  static List<double> mapGainsToFrequencies({
    required List<double> sourceGains,
    required List<double> targetFrequenciesHz,
    required double minDb,
    required double maxDb,
  }) {
    if (targetFrequenciesHz.isEmpty) return const [];
    if (sourceGains.isEmpty) {
      return List<double>.filled(targetFrequenciesHz.length, 0.0);
    }

    if (sourceGains.length == targetFrequenciesHz.length) {
      return List<double>.generate(
        targetFrequenciesHz.length,
        (i) => sourceGains[i].clamp(minDb, maxDb),
        growable: false,
      );
    }

    final sourceFreqs = sourceGains.length ==
            EqualizerHardwareInfo.canonical10BandFrequencies.length
        ? EqualizerHardwareInfo.canonical10BandFrequencies
        : EqualizerHardwareInfo.fallback5BandFrequencies;

    final count = math.min(sourceGains.length, sourceFreqs.length);
    final logSource = List<double>.generate(
      count,
      (i) => math.log(math.max(1.0, sourceFreqs[i])),
      growable: false,
    );

    return List<double>.generate(
      targetFrequenciesHz.length,
      (i) {
        final targetLog = math.log(math.max(1.0, targetFrequenciesHz[i]));
        if (targetLog <= logSource.first) {
          return sourceGains.first.clamp(minDb, maxDb);
        }
        if (targetLog >= logSource.last) {
          return sourceGains[count - 1].clamp(minDb, maxDb);
        }
        for (var j = 0; j < count - 1; j++) {
          if (targetLog >= logSource[j] && targetLog <= logSource[j + 1]) {
            final span = logSource[j + 1] - logSource[j];
            final t = span <= 0 ? 0.0 : (targetLog - logSource[j]) / span;
            final interpolated =
                sourceGains[j] + (sourceGains[j + 1] - sourceGains[j]) * t;
            return ((interpolated * 10).round() / 10.0).clamp(minDb, maxDb);
          }
        }
        return 0.0;
      },
      growable: false,
    );
  }

  /// Combines per-band user dB gains with approximate Bass Boost (low bands
  /// `<= 250 Hz`) and Treble Boost (high bands `>= 4 kHz`) offsets, clamped
  /// strictly inside the device's `[minDb, maxDb]` hardware range.
  static List<double> computeEffectiveBandGains({
    required List<EqualizerBand> bands,
    required double bassBoostPercent,
    required double trebleBoostPercent,
    required double minDb,
    required double maxDb,
  }) {
    final bassFactor = (bassBoostPercent / 100.0).clamp(0.0, 1.0);
    final trebleFactor = (trebleBoostPercent / 100.0).clamp(0.0, 1.0);

    return List<double>.generate(
      bands.length,
      (index) {
        final band = bands[index];
        final freq = band.centerFrequencyHz;
        var extra = 0.0;

        if (bassFactor > 0) {
          if (freq <= 80.0) {
            extra += bassFactor * maxBassBoostExtraDb;
          } else if (freq <= 160.0) {
            extra += bassFactor * (maxBassBoostExtraDb * 0.72);
          } else if (freq <= 260.0) {
            extra += bassFactor * (maxBassBoostExtraDb * 0.42);
          }
        }

        if (trebleFactor > 0) {
          if (freq >= 10000.0) {
            extra += trebleFactor * maxTrebleBoostExtraDb;
          } else if (freq >= 5500.0) {
            extra += trebleFactor * (maxTrebleBoostExtraDb * 0.75);
          } else if (freq >= 3400.0) {
            extra += trebleFactor * (maxTrebleBoostExtraDb * 0.45);
          }
        }

        return (band.gainDb + extra).clamp(minDb, maxDb);
      },
      growable: false,
    );
  }
}

/// Complete reactive snapshot for SonicFlow's Equalizer screen & backend.
class EqualizerState {
  const EqualizerState({
    this.isSupported = true,
    this.isSessionAttached = false,
    this.backendKind = EqualizerBackendKind.dynamicsProcessing10Band,
    this.unsupportedReason,
    this.isEnabled = false,
    this.minDecibels = -15.0,
    this.maxDecibels = 15.0,
    this.bands = const [],
    this.bassBoost = 0.0,
    this.trebleBoost = 0.0,
    this.preampDb = 0.0,
    this.activePresetId = BuiltInEqualizerPresets.normalPresetId,
    this.customPresets = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final bool isSupported;
  final bool isSessionAttached;
  final EqualizerBackendKind backendKind;
  final String? unsupportedReason;
  final bool isEnabled;
  final double minDecibels;
  final double maxDecibels;
  final List<EqualizerBand> bands;
  final double bassBoost;
  final double trebleBoost;
  final double preampDb;
  final String activePresetId;
  final List<EqualizerPreset> customPresets;
  final bool isLoading;
  final String? errorMessage;

  List<EqualizerPreset> get allPresets => [
        ...BuiltInEqualizerPresets.all,
        ...customPresets,
      ];

  String get activePresetName {
    if (activePresetId == BuiltInEqualizerPresets.customPresetId) {
      return 'Özel';
    }
    final builtIn = BuiltInEqualizerPresets.byId(activePresetId);
    if (builtIn != null) return builtIn.name;
    for (final custom in customPresets) {
      if (custom.id == activePresetId) return custom.name;
    }
    return 'Özel';
  }

  /// Human-readable hardware capability note shown honestly in the UI.
  String get backendDescription {
    if (!isSupported) {
      return unsupportedReason ??
          'Bu cihaz donanım ekolayzerini desteklemiyor.';
    }
    if (!isSessionAttached) {
      return 'Müzik oynatıldığında ekolayzer donanımına otomatik bağlanır.';
    }
    return switch (backendKind) {
      EqualizerBackendKind.dynamicsProcessing10Band =>
        '${bands.length} bant gerçek Android DSP (DynamicsProcessing) · Bass/Treble EQ bantlarıyla çalışır',
      EqualizerBackendKind.androidEqualizerNative =>
        'Cihazın ${bands.length} donanım bandı (AndroidEqualizer) · Bass/Treble EQ bantlarıyla çalışır',
      EqualizerBackendKind.unsupported =>
        unsupportedReason ?? 'Bu cihaz donanım ekolayzerini desteklemiyor.',
    };
  }

  EqualizerState copyWith({
    bool? isSupported,
    bool? isSessionAttached,
    EqualizerBackendKind? backendKind,
    String? unsupportedReason,
    bool clearUnsupportedReason = false,
    bool? isEnabled,
    double? minDecibels,
    double? maxDecibels,
    List<EqualizerBand>? bands,
    double? bassBoost,
    double? trebleBoost,
    double? preampDb,
    String? activePresetId,
    List<EqualizerPreset>? customPresets,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return EqualizerState(
      isSupported: isSupported ?? this.isSupported,
      isSessionAttached: isSessionAttached ?? this.isSessionAttached,
      backendKind: backendKind ?? this.backendKind,
      unsupportedReason: clearUnsupportedReason
          ? null
          : (unsupportedReason ?? this.unsupportedReason),
      isEnabled: isEnabled ?? this.isEnabled,
      minDecibels: minDecibels ?? this.minDecibels,
      maxDecibels: maxDecibels ?? this.maxDecibels,
      bands: bands ?? this.bands,
      bassBoost: bassBoost ?? this.bassBoost,
      trebleBoost: trebleBoost ?? this.trebleBoost,
      preampDb: preampDb ?? this.preampDb,
      activePresetId: activePresetId ?? this.activePresetId,
      customPresets: customPresets ?? this.customPresets,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
