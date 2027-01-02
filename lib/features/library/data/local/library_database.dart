import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../equalizer/domain/equalizer_models.dart';
import '../../../playlists/domain/playlist.dart';
import '../../domain/song.dart';

/// SQLite persistence layer for SonicFlow's music library, playlists,
/// favorites, and equalizer settings/presets.
///
/// Schema history:
/// - v1: `songs` table + `idx_songs_added_at`
/// - v2: `playlists` and `playlist_tracks` tables with `ON DELETE CASCADE`,
///       `UNIQUE(playlist_id, song_id)`, and ordered `position` index.
/// - v3: `favorites` table with `UNIQUE(song_id)`, `ON DELETE CASCADE`,
///       `idx_favorites_added_at`, and safe backfill from legacy `songs.is_favorite`.
/// - v4: `equalizer_settings` (singleton row) and `equalizer_presets` (user
///       custom profiles) preserving all existing songs, playlists, and favorites.
class LibraryDatabase {
  LibraryDatabase({
    DatabaseFactory? factory,
    this.customDatabasePath,
  }) : _factory = factory ?? databaseFactory;

  static const String databaseName = 'sonicflow_library.db';
  static const String songsTable = 'songs';
  static const String playlistsTable = 'playlists';
  static const String playlistTracksTable = 'playlist_tracks';
  static const String favoritesTable = 'favorites';
  static const String equalizerSettingsTable = 'equalizer_settings';
  static const String equalizerPresetsTable = 'equalizer_presets';
  static const int _schemaVersion = 4;

  final DatabaseFactory _factory;
  final String? customDatabasePath;

  Database? _database;

  Future<Database> _open() async {
    final existing = _database;
    if (existing != null && existing.isOpen) return existing;

    try {
      final dbPath = customDatabasePath ??
          p.join(await _factory.getDatabasesPath(), databaseName);

      _database = await _factory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: _schemaVersion,
          onConfigure: _onConfigure,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
      return _database!;
    } catch (error) {
      throw LibraryDatabaseException(
        'Müzik kütüphanesi veritabanı açılamadı.',
        cause: error,
      );
    }
  }

  Future<void> _onConfigure(Database db) async {
    // Required by SQLite so ON DELETE CASCADE works on playlist_tracks.
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $songsTable (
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

    await db.execute(
      'CREATE INDEX idx_songs_added_at ON $songsTable (added_at DESC)',
    );

    await _createPlaylistTables(db);
    await _createFavoritesTable(db);
    await _createEqualizerTables(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createPlaylistTables(db);
    }
    if (oldVersion < 3) {
      await _createFavoritesTable(db);
      // Backfill any existing songs marked favorite in v1/v2 without losing data.
      await db.execute('''
        INSERT OR IGNORE INTO $favoritesTable (song_id, added_at)
        SELECT id, added_at FROM $songsTable WHERE is_favorite = 1
      ''');
    }
    if (oldVersion < 4) {
      await _createEqualizerTables(db);
    }
  }

  Future<void> _createEqualizerTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $equalizerSettingsTable (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        enabled INTEGER NOT NULL DEFAULT 0,
        active_preset_id TEXT NOT NULL DEFAULT 'normal',
        band_gains_json TEXT NOT NULL DEFAULT '[]',
        bass_boost REAL NOT NULL DEFAULT 0.0,
        treble_boost REAL NOT NULL DEFAULT 0.0,
        preamp_db REAL NOT NULL DEFAULT 0.0,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $equalizerPresetsTable (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        band_gains_json TEXT NOT NULL,
        bass_boost REAL NOT NULL DEFAULT 0.0,
        treble_boost REAL NOT NULL DEFAULT 0.0,
        preamp_db REAL NOT NULL DEFAULT 0.0,
        created_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _createFavoritesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $favoritesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        song_id TEXT NOT NULL UNIQUE,
        added_at INTEGER NOT NULL,
        FOREIGN KEY (song_id) REFERENCES $songsTable(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_favorites_added_at
      ON $favoritesTable (added_at DESC)
    ''');
  }

  Future<void> _createPlaylistTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $playlistsTable (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $playlistTracksTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        playlist_id TEXT NOT NULL,
        song_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        added_at INTEGER NOT NULL,
        UNIQUE(playlist_id, song_id),
        FOREIGN KEY (playlist_id) REFERENCES $playlistsTable(id) ON DELETE CASCADE,
        FOREIGN KEY (song_id) REFERENCES $songsTable(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_playlist_tracks_order
      ON $playlistTracksTable (playlist_id, position ASC)
    ''');
  }

  // ---------------------------------------------------------------------------
  // Songs
  // ---------------------------------------------------------------------------

  /// Returns all stored songs ordered from most recently added to oldest.
  Future<List<Song>> fetchAllSongs() async {
    try {
      final db = await _open();
      final rows = await db.query(songsTable, orderBy: 'added_at DESC');
      return rows.map(Song.fromDbMap).toList();
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Kütüphane şarkıları okunamadı.',
        cause: error,
      );
    }
  }

  /// Finds an existing song by its SHA-256 [contentHash], if present.
  Future<Song?> findByContentHash(String contentHash) async {
    try {
      final db = await _open();
      final rows = await db.query(
        songsTable,
        where: 'content_hash = ?',
        whereArgs: [contentHash],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return Song.fromDbMap(rows.first);
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Mükerrer şarkı kontrolü yapılamadı.',
        cause: error,
      );
    }
  }

  /// Inserts a new [song] into the database.
  Future<void> insertSong(Song song) async {
    try {
      final db = await _open();
      await db.insert(
        songsTable,
        song.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Şarkı veritabanına kaydedilemedi.',
        cause: error,
      );
    }
  }

  /// Updates an existing song's stored file and cover paths (e.g. file repair).
  Future<void> updateFilePaths({
    required String id,
    required String filePath,
    String? coverPath,
  }) async {
    try {
      final db = await _open();
      await db.update(
        songsTable,
        {
          'file_path': filePath,
          'cover_path': coverPath,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Şarkı dosya yolu güncellenemedi.',
        cause: error,
      );
    }
  }

  /// Deletes the song matching [id]. Associated `playlist_tracks` rows cascade.
  Future<void> deleteSong(String id) async {
    try {
      final db = await _open();
      await db.delete(songsTable, where: 'id = ?', whereArgs: [id]);
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Şarkı veritabanından silinemedi.',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Playlists
  // ---------------------------------------------------------------------------

  /// Loads all playlists ordered by most recently updated, each hydrated with
  /// its ordered tracks (`position ASC`).
  Future<List<Playlist>> fetchAllPlaylistsWithSongs() async {
    try {
      final db = await _open();
      final playlistRows = await db.query(
        playlistsTable,
        orderBy: 'updated_at DESC, created_at DESC',
      );
      if (playlistRows.isEmpty) return const [];

      final joinedRows = await db.rawQuery('''
        SELECT
          pt.playlist_id AS pt_playlist_id,
          s.id,
          s.title,
          s.artist,
          s.album,
          s.file_path,
          s.file_name,
          s.duration_ms,
          s.cover_path,
          s.content_hash,
          s.added_at,
          s.artwork_index,
          s.is_favorite,
          s.play_count
        FROM $playlistTracksTable pt
        INNER JOIN $songsTable s ON s.id = pt.song_id
        ORDER BY pt.playlist_id ASC, pt.position ASC
      ''');

      final songsByPlaylist = <String, List<Song>>{};
      for (final row in joinedRows) {
        final playlistId = row['pt_playlist_id'] as String;
        songsByPlaylist
            .putIfAbsent(playlistId, () => <Song>[])
            .add(Song.fromDbMap(row));
      }

      return playlistRows.map((row) {
        final id = row['id'] as String;
        return Playlist.fromDbMap(
          row,
          songs: List.unmodifiable(songsByPlaylist[id] ?? const <Song>[]),
        );
      }).toList(growable: false);
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Çalma listeleri okunamadı.',
        cause: error,
      );
    }
  }

  /// Inserts a new empty playlist record.
  Future<void> insertPlaylist({
    required String id,
    required String name,
    required DateTime now,
  }) async {
    try {
      final db = await _open();
      final timestamp = now.millisecondsSinceEpoch;
      await db.insert(
        playlistsTable,
        {
          'id': id,
          'name': name,
          'created_at': timestamp,
          'updated_at': timestamp,
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Çalma listesi oluşturulamadı.',
        cause: error,
      );
    }
  }

  /// Deletes a playlist. Cascading FK cleans `playlist_tracks` without touching
  /// any rows in `songs`.
  Future<void> deletePlaylist(String playlistId) async {
    try {
      final db = await _open();
      await db.delete(
        playlistsTable,
        where: 'id = ?',
        whereArgs: [playlistId],
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Çalma listesi silinemedi.',
        cause: error,
      );
    }
  }

  /// Appends [songIds] to [playlistId] in order, skipping duplicates enforced
  /// both by query check and `UNIQUE(playlist_id, song_id)`.
  Future<PlaylistAddResult> addSongsToPlaylist({
    required String playlistId,
    required List<String> songIds,
    required DateTime now,
  }) async {
    if (songIds.isEmpty) {
      return const PlaylistAddResult(addedCount: 0, duplicateCount: 0);
    }

    try {
      final db = await _open();
      return await db.transaction<PlaylistAddResult>((txn) async {
        final existingRows = await txn.query(
          playlistTracksTable,
          columns: ['song_id', 'position'],
          where: 'playlist_id = ?',
          whereArgs: [playlistId],
        );

        final existingIds = <String>{};
        var maxPos = -1;
        for (final row in existingRows) {
          existingIds.add(row['song_id'] as String);
          final pos = (row['position'] as int?) ?? -1;
          if (pos > maxPos) maxPos = pos;
        }

        final seenInBatch = <String>{};
        var added = 0;
        var duplicates = 0;
        final timestamp = now.millisecondsSinceEpoch;

        for (final songId in songIds) {
          if (!seenInBatch.add(songId) || existingIds.contains(songId)) {
            duplicates++;
            continue;
          }

          maxPos++;
          final insertedId = await txn.insert(
            playlistTracksTable,
            {
              'playlist_id': playlistId,
              'song_id': songId,
              'position': maxPos,
              'added_at': timestamp,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (insertedId > 0) {
            existingIds.add(songId);
            added++;
          } else {
            maxPos--;
            duplicates++;
          }
        }

        if (added > 0) {
          await txn.update(
            playlistsTable,
            {'updated_at': timestamp},
            where: 'id = ?',
            whereArgs: [playlistId],
          );
        }

        return PlaylistAddResult(
          addedCount: added,
          duplicateCount: duplicates,
        );
      });
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Şarkılar çalma listesine eklenemedi.',
        cause: error,
      );
    }
  }

  /// Removes [songId] from [playlistId] and compacts remaining `position`
  /// values cleanly inside one transaction. Main library songs are untouched.
  Future<void> removeSongFromPlaylist({
    required String playlistId,
    required String songId,
    required DateTime now,
  }) async {
    try {
      final db = await _open();
      await db.transaction<void>((txn) async {
        await txn.delete(
          playlistTracksTable,
          where: 'playlist_id = ? AND song_id = ?',
          whereArgs: [playlistId, songId],
        );

        final remaining = await txn.query(
          playlistTracksTable,
          columns: ['id'],
          where: 'playlist_id = ?',
          whereArgs: [playlistId],
          orderBy: 'position ASC',
        );

        for (var i = 0; i < remaining.length; i++) {
          await txn.update(
            playlistTracksTable,
            {'position': i},
            where: 'id = ?',
            whereArgs: [remaining[i]['id']],
          );
        }

        await txn.update(
          playlistsTable,
          {'updated_at': now.millisecondsSinceEpoch},
          where: 'id = ?',
          whereArgs: [playlistId],
        );
      });
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Şarkı çalma listesinden çıkarılamadı.',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Favorites
  // ---------------------------------------------------------------------------

  /// Returns all favorite songs ordered from most recently favorited to oldest.
  Future<List<Song>> fetchFavoriteSongs() async {
    try {
      final db = await _open();
      final rows = await db.rawQuery('''
        SELECT
          s.id,
          s.title,
          s.artist,
          s.album,
          s.file_path,
          s.file_name,
          s.duration_ms,
          s.cover_path,
          s.content_hash,
          s.added_at,
          s.artwork_index,
          1 AS is_favorite,
          s.play_count
        FROM $favoritesTable f
        INNER JOIN $songsTable s ON s.id = f.song_id
        ORDER BY f.added_at DESC, f.id DESC
      ''');
      return rows.map(Song.fromDbMap).toList(growable: false);
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Favori şarkılar okunamadı.',
        cause: error,
      );
    }
  }

  /// Adds [songId] to favorites atomically, ignoring duplicates via
  /// `UNIQUE(song_id)` and keeping `songs.is_favorite` synchronized.
  ///
  /// Returns `true` if the song was newly added, or `false` if already present.
  Future<bool> addFavorite({
    required String songId,
    required DateTime now,
  }) async {
    try {
      final db = await _open();
      return await db.transaction<bool>((txn) async {
        final insertedId = await txn.insert(
          favoritesTable,
          {
            'song_id': songId,
            'added_at': now.millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        await txn.update(
          songsTable,
          {'is_favorite': 1},
          where: 'id = ?',
          whereArgs: [songId],
        );
        return insertedId > 0;
      });
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Şarkı favorilere eklenemedi.',
        cause: error,
      );
    }
  }

  /// Removes [songId] from favorites atomically while keeping the song itself
  /// intact in `songs` and any playlists.
  ///
  /// Returns `true` if a favorite record was removed.
  Future<bool> removeFavorite(String songId) async {
    try {
      final db = await _open();
      return await db.transaction<bool>((txn) async {
        final removed = await txn.delete(
          favoritesTable,
          where: 'song_id = ?',
          whereArgs: [songId],
        );
        await txn.update(
          songsTable,
          {'is_favorite': 0},
          where: 'id = ?',
          whereArgs: [songId],
        );
        return removed > 0;
      });
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Şarkı favorilerden çıkarılamadı.',
        cause: error,
      );
    }
  }

  /// Atomically toggles [songId] in favorites and returns the new favorite state.
  Future<bool> toggleFavorite({
    required String songId,
    required DateTime now,
  }) async {
    try {
      final db = await _open();
      return await db.transaction<bool>((txn) async {
        final existing = await txn.query(
          favoritesTable,
          columns: ['id'],
          where: 'song_id = ?',
          whereArgs: [songId],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          await txn.delete(
            favoritesTable,
            where: 'song_id = ?',
            whereArgs: [songId],
          );
          await txn.update(
            songsTable,
            {'is_favorite': 0},
            where: 'id = ?',
            whereArgs: [songId],
          );
          return false;
        }

        await txn.insert(
          favoritesTable,
          {
            'song_id': songId,
            'added_at': now.millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        await txn.update(
          songsTable,
          {'is_favorite': 1},
          where: 'id = ?',
          whereArgs: [songId],
        );
        return true;
      });
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Favori durumu güncellenemedi.',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Equalizer Settings & Custom Presets
  // ---------------------------------------------------------------------------

  Future<PersistedEqualizerSettings?> fetchEqualizerSettings() async {
    try {
      final db = await _open();
      final rows = await db.query(
        equalizerSettingsTable,
        where: 'id = 1',
        limit: 1,
      );
      if (rows.isEmpty) return null;
      final row = rows.first;
      return PersistedEqualizerSettings(
        isEnabled: ((row['enabled'] as int?) ?? 0) == 1,
        activePresetId: (row['active_preset_id'] as String?) ??
            BuiltInEqualizerPresets.normalPresetId,
        bandGains: _decodeGainList(row['band_gains_json'] as String?),
        bassBoost: ((row['bass_boost'] as num?) ?? 0.0).toDouble(),
        trebleBoost: ((row['treble_boost'] as num?) ?? 0.0).toDouble(),
        preampDb: ((row['preamp_db'] as num?) ?? 0.0).toDouble(),
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Ekolayzer ayarları okunamadı.',
        cause: error,
      );
    }
  }

  Future<void> upsertEqualizerSettings({
    required PersistedEqualizerSettings settings,
    required DateTime now,
  }) async {
    try {
      final db = await _open();
      await db.insert(
        equalizerSettingsTable,
        {
          'id': 1,
          'enabled': settings.isEnabled ? 1 : 0,
          'active_preset_id': settings.activePresetId,
          'band_gains_json': jsonEncode(settings.bandGains),
          'bass_boost': settings.bassBoost,
          'treble_boost': settings.trebleBoost,
          'preamp_db': settings.preampDb,
          'updated_at': now.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Ekolayzer ayarları kaydedilemedi.',
        cause: error,
      );
    }
  }

  Future<List<EqualizerPreset>> fetchEqualizerPresets() async {
    try {
      final db = await _open();
      final rows = await db.query(
        equalizerPresetsTable,
        orderBy: 'created_at DESC',
      );
      return rows.map((row) {
        final createdAtMs = (row['created_at'] as int?) ?? 0;
        return EqualizerPreset(
          id: row['id'] as String,
          name: row['name'] as String,
          bandGains: _decodeGainList(row['band_gains_json'] as String?),
          bassBoost: ((row['bass_boost'] as num?) ?? 0.0).toDouble(),
          trebleBoost: ((row['treble_boost'] as num?) ?? 0.0).toDouble(),
          preampDb: ((row['preamp_db'] as num?) ?? 0.0).toDouble(),
          isBuiltIn: false,
          createdAt: createdAtMs > 0
              ? DateTime.fromMillisecondsSinceEpoch(createdAtMs)
              : null,
        );
      }).toList(growable: false);
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Ekolayzer profilleri okunamadı.',
        cause: error,
      );
    }
  }

  Future<void> insertEqualizerPreset({
    required EqualizerPreset preset,
    required DateTime now,
  }) async {
    try {
      final db = await _open();
      await db.insert(
        equalizerPresetsTable,
        {
          'id': preset.id,
          'name': preset.name,
          'band_gains_json': jsonEncode(preset.bandGains),
          'bass_boost': preset.bassBoost,
          'treble_boost': preset.trebleBoost,
          'preamp_db': preset.preampDb,
          'created_at': now.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Ekolayzer profili kaydedilemedi.',
        cause: error,
      );
    }
  }

  Future<void> deleteEqualizerPreset(String presetId) async {
    try {
      final db = await _open();
      await db.delete(
        equalizerPresetsTable,
        where: 'id = ?',
        whereArgs: [presetId],
      );
    } catch (error) {
      if (error is LibraryDatabaseException) rethrow;
      throw LibraryDatabaseException(
        'Ekolayzer profili silinemedi.',
        cause: error,
      );
    }
  }

  List<double> _decodeGainList(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const [];
      return decoded
          .whereType<num>()
          .map((value) => value.toDouble())
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
