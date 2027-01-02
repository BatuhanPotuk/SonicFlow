import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ses/features/equalizer/data/equalizer_repository_impl.dart';
import 'package:ses/features/equalizer/domain/equalizer_engine.dart';
import 'package:ses/features/equalizer/domain/equalizer_models.dart';
import 'package:ses/features/equalizer/presentation/equalizer_controller.dart';
import 'package:ses/features/favorites/data/favorites_repository_impl.dart';
import 'package:ses/features/library/data/local/library_database.dart';
import 'package:ses/features/library/data/services/audio_storage_service.dart';
import 'package:ses/features/playlists/data/playlist_repository_impl.dart';

class FakeEqualizerAudioBackend implements EqualizerAudioBackend {
  FakeEqualizerAudioBackend({
    EqualizerHardwareInfo? initialInfo,
  }) : _info = initialInfo ??
            const EqualizerHardwareInfo(
              isSupported: true,
              backendKind: EqualizerBackendKind.dynamicsProcessing10Band,
              centerFrequenciesHz:
                  EqualizerHardwareInfo.canonical10BandFrequencies,
              minDecibels: -15.0,
              maxDecibels: 15.0,
              isSessionAttached: true,
            );

  final StreamController<EqualizerHardwareInfo> _controller =
      StreamController<EqualizerHardwareInfo>.broadcast();

  EqualizerHardwareInfo _info;
  int applyCallCount = 0;
  bool lastEnabled = false;
  List<double> lastEffectiveGains = const [];
  double lastPreampDb = 0.0;

  @override
  EqualizerHardwareInfo get currentHardwareInfo => _info;

  @override
  Stream<EqualizerHardwareInfo> get hardwareInfoStream => _controller.stream;

  void emitHardwareInfo(EqualizerHardwareInfo next) {
    _info = next;
    _controller.add(next);
  }

  @override
  Future<void> applyParameters({
    required bool enabled,
    required List<double> effectiveBandGainsDb,
    required double preampDb,
  }) async {
    applyCallCount++;
    lastEnabled = enabled;
    lastEffectiveGains = List<double>.unmodifiable(effectiveBandGainsDb);
    lastPreampDb = preampDb;
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sonicflow_day14_eq_');
    dbPath = p.join(tempDir.path, 'sonicflow_eq_test.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'migrates v3 SQLite database to v4 without losing existing songs, playlists, or favorites',
    () async {
      final v3Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE songs (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                artist TEXT NOT NULL,
                album TEXT NOT NULL,
                file_path TEXT NOT NULL,
                file_name TEXT NOT NULL,
                duration_ms INTEGER NOT NULL DEFAULT 0,
                cover_path TEXT,
                content_hash TEXT NOT NULL UNIQUE,
                added_at INTEGER NOT NULL,
                artwork_index INTEGER NOT NULL DEFAULT 0,
                is_favorite INTEGER NOT NULL DEFAULT 0,
                play_count INTEGER NOT NULL DEFAULT 0
              )
            ''');
            await db.execute('''
              CREATE TABLE playlists (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE playlist_tracks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                playlist_id TEXT NOT NULL,
                song_id TEXT NOT NULL,
                position INTEGER NOT NULL,
                added_at INTEGER NOT NULL,
                UNIQUE(playlist_id, song_id),
                FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE,
                FOREIGN KEY (song_id) REFERENCES songs(id) ON DELETE CASCADE
              )
            ''');
            await db.execute('''
              CREATE TABLE favorites (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                song_id TEXT NOT NULL UNIQUE,
                added_at INTEGER NOT NULL,
                FOREIGN KEY (song_id) REFERENCES songs(id) ON DELETE CASCADE
              )
            ''');
          },
        ),
      );

      final mp3 = File(p.join(tempDir.path, 'keep.mp3'));
      await mp3.writeAsBytes([1, 2, 3, 4]);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await v3Db.insert('songs', {
        'id': 'song-1',
        'title': 'Korunan Şarkı',
        'artist': 'Sanatçı',
        'album': 'Albüm',
        'file_path': mp3.path,
        'file_name': 'keep.mp3',
        'duration_ms': 180000,
        'cover_path': null,
        'content_hash': 'hash-keep-1',
        'added_at': nowMs,
        'artwork_index': 0,
        'is_favorite': 1,
        'play_count': 2,
      });
      await v3Db.insert('playlists', {
        'id': 'pl-1',
        'name': 'Mevcut Liste',
        'created_at': nowMs,
        'updated_at': nowMs,
      });
      await v3Db.insert('playlist_tracks', {
        'playlist_id': 'pl-1',
        'song_id': 'song-1',
        'position': 0,
        'added_at': nowMs,
      });
      await v3Db.insert('favorites', {
        'song_id': 'song-1',
        'added_at': nowMs,
      });
      await v3Db.close();

      // Open with v4 LibraryDatabase.
      final db = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final storage =
          AudioStorageService(rootDirectoryProvider: () async => tempDir);
      final playlistRepo = PlaylistRepositoryImpl(database: db, storage: storage);
      final favRepo = FavoritesRepositoryImpl(database: db, storage: storage);
      final eqRepo = EqualizerRepositoryImpl(database: db);

      expect(await db.fetchAllSongs(), hasLength(1));
      expect((await playlistRepo.getAllPlaylists()), hasLength(1));
      expect((await favRepo.getFavoriteSongs()), hasLength(1));

      await eqRepo.saveSettings(
        const PersistedEqualizerSettings(
          isEnabled: true,
          activePresetId: 'rock',
          bandGains: [4.5, 3.5, 2.0, -1.0, -1.5, 0.5, 2.5, 3.5, 4.5, 4.0],
          bassBoost: 15.0,
          trebleBoost: 15.0,
          preampDb: -1.0,
        ),
      );
      final loaded = await eqRepo.loadSettings();
      expect(loaded, isNotNull);
      expect(loaded!.isEnabled, isTrue);
      expect(loaded.activePresetId, 'rock');
      expect(loaded.preampDb, -1.0);

      await db.close();
    },
  );

  test(
    'supports toggle, all 7 presets, custom band edits, Bass/Treble/Preamp, save/select/delete preset, reset, and restart persistence',
    () async {
      final db = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final eqRepo = EqualizerRepositoryImpl(database: db);
      final backend = FakeEqualizerAudioBackend();
      final controller = EqualizerController(
        repository: eqRepo,
        backend: backend,
        nativeThrottleDuration: Duration.zero,
      );

      await controller.load();
      expect(controller.isEnabled, isFalse);
      expect(controller.state.bands, hasLength(10));

      // 1. Enable & disable bypass check.
      await controller.setEnabled(true);
      expect(controller.isEnabled, isTrue);
      expect(backend.lastEnabled, isTrue);

      await controller.setEnabled(false);
      expect(controller.isEnabled, isFalse);
      expect(backend.lastEnabled, isFalse);

      await controller.setEnabled(true);

      // 2. Apply every built-in preset and verify hardware bounds & values.
      for (final preset in BuiltInEqualizerPresets.all) {
        await controller.selectPreset(preset.id);
        expect(controller.state.activePresetId, preset.id);
        expect(controller.state.activePresetName, preset.name);
        expect(backend.lastEffectiveGains, hasLength(10));
        for (final g in backend.lastEffectiveGains) {
          expect(g, inInclusiveRange(-15.0, 15.0));
        }
      }

      // 3. Edit single band -> switches automatically to "Özel".
      controller.setBandGain(0, 7.5, commit: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.state.activePresetName, 'Özel');
      expect(controller.state.bands[0].gainDb, 7.5);

      // 4. Bass Boost, Treble Boost, and Preamp (positive & negative).
      controller.setBassBoost(50.0, commit: true);
      controller.setTrebleBoost(50.0, commit: true);
      controller.setPreampDb(3.5, commit: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.state.bassBoost, 50.0);
      expect(controller.state.trebleBoost, 50.0);
      expect(backend.lastPreampDb, 3.5);
      // Effective low band includes Bass Boost extra dB (+3.0 dB at 50%).
      expect(backend.lastEffectiveGains[0], closeTo(10.5, 0.05));

      controller.setPreampDb(-4.0, commit: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(backend.lastPreampDb, -4.0);

      // 5. Save custom preset, reset, then re-select saved preset.
      final savedPreset = await controller.saveCustomPreset('Kulaklık');
      expect(savedPreset, isNotNull);
      expect(controller.state.customPresets, hasLength(1));
      expect(controller.state.activePresetName, 'Kulaklık');

      await controller.reset();
      expect(controller.state.activePresetName, 'Normal');
      expect(controller.state.bands.every((b) => b.gainDb == 0.0), isTrue);
      expect(controller.state.bassBoost, 0.0);
      expect(controller.state.trebleBoost, 0.0);
      expect(controller.state.preampDb, 0.0);

      await controller.selectPreset(savedPreset!.id);
      expect(controller.state.activePresetName, 'Kulaklık');
      expect(controller.state.bands[0].gainDb, 7.5);
      expect(controller.state.bassBoost, 50.0);
      expect(controller.state.preampDb, -4.0);

      // 6. Simulate app restart (close + reopen SQLite) -> settings & custom preset survive.
      controller.dispose();
      await backend.dispose();
      await db.close();

      final restartedDb = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final restartedRepo = EqualizerRepositoryImpl(database: restartedDb);
      final restartedBackend = FakeEqualizerAudioBackend();
      final restartedController = EqualizerController(
        repository: restartedRepo,
        backend: restartedBackend,
        nativeThrottleDuration: Duration.zero,
      );
      await restartedController.load();

      expect(restartedController.isEnabled, isTrue);
      expect(restartedController.state.activePresetName, 'Kulaklık');
      expect(restartedController.state.bands[0].gainDb, 7.5);
      expect(restartedController.state.bassBoost, 50.0);
      expect(restartedController.state.preampDb, -4.0);
      expect(restartedController.state.customPresets, hasLength(1));

      // Delete custom preset -> removed cleanly, active preset falls back to "Özel".
      final deleted =
          await restartedController.deleteCustomPreset(savedPreset.id);
      expect(deleted, isTrue);
      expect(restartedController.state.customPresets, isEmpty);
      expect(restartedController.state.activePresetName, 'Özel');

      restartedController.dispose();
      await restartedBackend.dispose();
      await restartedDb.close();
    },
  );

  test(
    're-applies settings on audio session change, maps 5-band fallback cleanly, throttles rapid drags, and handles unsupported devices safely',
    () async {
      final db = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final eqRepo = EqualizerRepositoryImpl(database: db);
      final backend = FakeEqualizerAudioBackend();
      final controller = EqualizerController(
        repository: eqRepo,
        backend: backend,
        nativeThrottleDuration: const Duration(milliseconds: 50),
      );

      await controller.load();
      await controller.setEnabled(true);
      await controller.selectPreset('rock');

      // Rapid 25-step slider drag -> throttled so native calls stay bounded.
      final callsBeforeDrag = backend.applyCallCount;
      for (var i = 1; i <= 25; i++) {
        controller.setBandGain(0, i * 0.5);
      }
      expect(backend.applyCallCount - callsBeforeDrag, lessThanOrEqualTo(2));
      await controller.commitPendingChanges();
      expect(backend.lastEffectiveGains[0], closeTo(12.5 + 0.9, 0.2));

      // Simulate audio session change falling back to a 5-band AndroidEqualizer (-12..+12 dB).
      final callsBeforeSessionChange = backend.applyCallCount;
      backend.emitHardwareInfo(
        const EqualizerHardwareInfo(
          isSupported: true,
          backendKind: EqualizerBackendKind.androidEqualizerNative,
          centerFrequenciesHz: EqualizerHardwareInfo.fallback5BandFrequencies,
          minDecibels: -12.0,
          maxDecibels: 12.0,
          isSessionAttached: true,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.state.bands, hasLength(5));
      expect(backend.applyCallCount, greaterThan(callsBeforeSessionChange));
      for (final g in backend.lastEffectiveGains) {
        expect(g, inInclusiveRange(-12.0, 12.0));
      }

      // Simulate unsupported device -> disables cleanly without throwing.
      backend.emitHardwareInfo(const EqualizerHardwareInfo.unsupported());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.isSupported, isFalse);
      expect(controller.isEnabled, isFalse);
      await controller.setEnabled(true);
      expect(controller.isEnabled, isFalse);

      controller.dispose();
      await backend.dispose();
      await db.close();
    },
  );
}
