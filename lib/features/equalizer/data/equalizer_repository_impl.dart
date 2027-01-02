import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../library/data/local/library_database.dart';
import '../domain/equalizer_models.dart';
import '../domain/equalizer_repository.dart';

/// Persistent [EqualizerRepository] backed by SonicFlow's single SQLite
/// [LibraryDatabase] (`equalizer_settings` and `equalizer_presets` tables).
class EqualizerRepositoryImpl implements EqualizerRepository {
  EqualizerRepositoryImpl({required this.database});

  static int _idCounter = 0;

  final LibraryDatabase database;

  @override
  Future<PersistedEqualizerSettings?> loadSettings() async {
    if (kIsWeb) return null;
    return database.fetchEqualizerSettings();
  }

  @override
  Future<void> saveSettings(PersistedEqualizerSettings settings) async {
    if (kIsWeb) return;
    await database.upsertEqualizerSettings(
      settings: settings,
      now: DateTime.now(),
    );
  }

  @override
  Future<List<EqualizerPreset>> getCustomPresets() async {
    if (kIsWeb) return const [];
    return database.fetchEqualizerPresets();
  }

  @override
  Future<EqualizerPreset> saveCustomPreset({
    required String name,
    required List<double> bandGains,
    required double bassBoost,
    required double trebleBoost,
    required double preampDb,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const LibraryDatabaseException('Lütfen geçerli bir profil adı girin.');
    }

    final now = DateTime.now();
    final preset = EqualizerPreset(
      id: 'eq_${now.microsecondsSinceEpoch}_${++_idCounter}',
      name: trimmed,
      bandGains: List<double>.unmodifiable(bandGains),
      bassBoost: bassBoost,
      trebleBoost: trebleBoost,
      preampDb: preampDb,
      isBuiltIn: false,
      createdAt: now,
    );

    if (!kIsWeb) {
      await database.insertEqualizerPreset(preset: preset, now: now);
    }
    return preset;
  }

  @override
  Future<void> deleteCustomPreset(String presetId) async {
    if (kIsWeb) return;
    await database.deleteEqualizerPreset(presetId);
  }
}
