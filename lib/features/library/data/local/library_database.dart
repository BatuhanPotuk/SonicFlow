import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../playlists/domain/playlist.dart';
import '../../domain/song.dart';

/// SQLite persistence layer for SonicFlow's music library and playlists.
///
/// Schema history:
/// - v1: `songs` table + `idx_songs_added_at`
/// - v2: `playlists` and `playlist_tracks` tables with `ON DELETE CASCADE`,
///       `UNIQUE(playlist_id, song_id)`, and ordered `position` index.
class LibraryDatabase {
  LibraryDatabase({
    DatabaseFactory? factory,
    this.customDatabasePath,
  }) : _factory = factory ?? databaseFactory;

  static const String databaseName = 'sonicflow_library.db';
  static const String songsTable = 'songs';
  static const String playlistsTable = 'playlists';
  static const String playlistTracksTable = 'playlist_tracks';
  static const int _schemaVersion = 2;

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
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createPlaylistTables(db);
    }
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

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
