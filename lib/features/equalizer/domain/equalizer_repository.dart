import 'equalizer_models.dart';

/// Persistence contract for SonicFlow's equalizer state and user presets.
abstract interface class EqualizerRepository {
  Future<PersistedEqualizerSettings?> loadSettings();
  Future<void> saveSettings(PersistedEqualizerSettings settings);
  Future<List<EqualizerPreset>> getCustomPresets();
  Future<EqualizerPreset> saveCustomPreset({
    required String name,
    required List<double> bandGains,
    required double bassBoost,
    required double trebleBoost,
    required double preampDb,
  });
  Future<void> deleteCustomPreset(String presetId);
}
