import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/song.dart';

/// SQLite persistence layer for SonicFlow's music library.
class LibraryDatabase {
  LibraryDatabase({
    DatabaseFactory? factory,
    this.customDatabasePath,
  }) : _factory = factory ?? databaseFactory;

  static const String databaseName = 'sonicflow_library.db';
  static const String songsTable = 'songs';
  static const int _schemaVersion = 1;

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
          onCreate: _onCreate,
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
  }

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

  /// Deletes the song matching [id].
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

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
