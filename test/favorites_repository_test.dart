import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ses/features/favorites/data/favorites_repository_impl.dart';
import 'package:ses/features/favorites/presentation/favorites_controller.dart';
import 'package:ses/features/library/data/library_repository_impl.dart';
import 'package:ses/features/library/data/local/library_database.dart';
import 'package:ses/features/library/data/services/audio_storage_service.dart';
import 'package:ses/features/library/data/services/mp3_metadata_service.dart';
import 'package:ses/features/library/domain/picked_audio_file.dart';
import 'package:ses/features/playlists/data/playlist_repository_impl.dart';

PickedAudioFile _dummyMp3(String name, int seed) {
  final bytes = Uint8List.fromList(
    List<int>.generate(512, (i) => (i + seed * 37) % 251),
  );
  return PickedAudioFile(
    name: name,
    extension: 'mp3',
    size: bytes.length,
    openRead: () => Stream.value(bytes),
  );
}

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sonicflow_day12_fav_');
    dbPath = p.join(tempDir.path, 'sonicflow_favorites_test.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'migrates v2 SQLite database to v3 preserving songs/playlists and backfilling legacy favorites',
    () async {
      // 1. Build a real v2 database with existing songs and a playlist.
      final v2Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 2,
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
          },
        ),
      );

      final fileA = File(p.join(tempDir.path, 'fav_legacy.mp3'));
      final fileB = File(p.join(tempDir.path, 'normal_legacy.mp3'));
      await fileA.writeAsBytes([1, 2, 3, 4]);
      await fileB.writeAsBytes([5, 6, 7, 8]);
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      await v2Db.insert('songs', {
        'id': 'song-legacy-fav',
        'title': 'Eski Favori',
        'artist': 'Sanatçı A',
        'album': 'Albüm A',
        'file_path': fileA.path,
        'file_name': 'fav_legacy.mp3',
        'duration_ms': 195000,
        'cover_path': null,
        'content_hash': 'hash-fav-legacy',
        'added_at': nowMs,
        'artwork_index': 0,
        'is_favorite': 1,
        'play_count': 3,
      });
      await v2Db.insert('songs', {
        'id': 'song-legacy-normal',
        'title': 'Normal Şarkı',
        'artist': 'Sanatçı B',
        'album': 'Albüm B',
        'file_path': fileB.path,
        'file_name': 'normal_legacy.mp3',
        'duration_ms': 160000,
        'cover_path': null,
        'content_hash': 'hash-normal-legacy',
        'added_at': nowMs + 1000,
        'artwork_index': 1,
        'is_favorite': 0,
        'play_count': 0,
      });
      await v2Db.insert('playlists', {
        'id': 'pl-legacy',
        'name': 'Mevcut Liste',
        'created_at': nowMs,
        'updated_at': nowMs,
      });
      await v2Db.insert('playlist_tracks', {
        'playlist_id': 'pl-legacy',
        'song_id': 'song-legacy-normal',
        'position': 0,
        'added_at': nowMs,
      });
      await v2Db.close();

      // 2. Reopen with v3 LibraryDatabase.
      final db = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final storage =
          AudioStorageService(rootDirectoryProvider: () async => tempDir);
      final playlistRepo = PlaylistRepositoryImpl(database: db, storage: storage);
      final favRepo = FavoritesRepositoryImpl(database: db, storage: storage);

      // Existing songs and playlists survive migration intact.
      expect(await db.fetchAllSongs(), hasLength(2));
      final playlists = await playlistRepo.getAllPlaylists();
      expect(playlists, hasLength(1));
      expect(playlists.first.name, 'Mevcut Liste');
      expect(playlists.first.songs.map((s) => s.id), ['song-legacy-normal']);

      // Legacy is_favorite=1 song was safely backfilled into favorites table.
      final favorites = await favRepo.getFavoriteSongs();
      expect(favorites.map((s) => s.id).toList(), ['song-legacy-fav']);
      expect(favorites.first.isFavorite, isTrue);

      await db.close();
    },
  );

  test(
    'supports add, duplicate prevention, toggle, restart persistence, missing file flag, and cascade delete',
    () async {
      final db = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final storage =
          AudioStorageService(rootDirectoryProvider: () async => tempDir);
      final libraryRepo = LibraryRepositoryImpl(
        database: db,
        storage: storage,
        metadataService: const Mp3MetadataService(useIsolate: false),
      );
      final favRepo = FavoritesRepositoryImpl(database: db, storage: storage);
      final controller = FavoritesController(repository: favRepo);

      final imported = await libraryRepo.importFiles([
        _dummyMp3('01_alpha.mp3', 1),
        _dummyMp3('02_beta.mp3', 2),
        _dummyMp3('03_gamma.mp3', 3),
      ]);
      expect(imported.addedCount, 3);
      final songA = imported.addedSongs[0];
      final songB = imported.addedSongs[1];
      final songC = imported.addedSongs[2];

      // Initially empty.
      await controller.loadFavorites();
      expect(controller.count, 0);
      expect(controller.isEmpty, isTrue);

      // Add songA & songB.
      expect(await controller.addFavorite(songA), isTrue);
      expect(await controller.addFavorite(songB), isTrue);
      expect(controller.count, 2);
      expect(controller.isFavorite(songA.id), isTrue);
      expect(controller.isFavorite(songB.id), isTrue);
      expect(controller.isFavorite(songC.id), isFalse);

      // Duplicate add is blocked both in controller and SQLite UNIQUE constraint.
      expect(await controller.addFavorite(songA), isFalse);
      expect(await favRepo.addFavorite(songA.id), isFalse);
      expect((await favRepo.getFavoriteSongs()), hasLength(2));

      // Toggle removes songB and adds songC.
      expect(await controller.toggleFavorite(songB), isFalse);
      expect(await controller.toggleFavorite(songC), isTrue);
      expect(controller.count, 2);
      expect(controller.isFavorite(songA.id), isTrue);
      expect(controller.isFavorite(songB.id), isFalse);
      expect(controller.isFavorite(songC.id), isTrue);

      // Simulate missing file on disk for songC.
      await File(songC.filePath).delete();

      // Simulate app restart (close + reopen SQLite database).
      controller.dispose();
      await db.close();

      final restartedDb = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final restartedFavRepo = FavoritesRepositoryImpl(
        database: restartedDb,
        storage: storage,
      );
      final restartedLibraryRepo = LibraryRepositoryImpl(
        database: restartedDb,
        storage: storage,
      );
      final restartedController =
          FavoritesController(repository: restartedFavRepo);
      await restartedController.loadFavorites();

      expect(restartedController.count, 2);
      expect(restartedController.isFavorite(songA.id), isTrue);
      expect(restartedController.isFavorite(songC.id), isTrue);
      final reloadedC = restartedController.favoriteSongs
          .firstWhere((s) => s.id == songC.id);
      expect(reloadedC.isMissingFile, isTrue);

      // Deleting songA from library cascades and removes it from favorites too.
      await restartedLibraryRepo.deleteSong(songA);
      await restartedController.loadFavorites(silent: true);
      expect(restartedController.count, 1);
      expect(restartedController.isFavorite(songA.id), isFalse);

      restartedController.dispose();
      await restartedDb.close();
    },
  );
}
