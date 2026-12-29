import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ses/core/errors/app_exception.dart';
import 'package:ses/features/library/data/library_repository_impl.dart';
import 'package:ses/features/library/data/local/library_database.dart';
import 'package:ses/features/library/data/services/audio_storage_service.dart';
import 'package:ses/features/library/data/services/mp3_metadata_service.dart';
import 'package:ses/features/library/domain/picked_audio_file.dart';
import 'package:ses/features/playlists/data/playlist_repository_impl.dart';

PickedAudioFile _dummyMp3(String name, int seed) {
  final bytes = Uint8List.fromList(
    List<int>.generate(512, (i) => (i + seed * 31) % 251),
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
    tempDir = await Directory.systemTemp.createTemp('sonicflow_day11_pl_');
    dbPath = p.join(tempDir.path, 'sonicflow_playlists_test.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('migrates v1 SQLite database to v2 without losing existing user songs',
      () async {
    // 1. Create a real v1 schema database with an existing song row.
    final v1Db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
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
        },
      ),
    );
    final mp3File = File(p.join(tempDir.path, 'legacy.mp3'));
    await mp3File.writeAsBytes([1, 2, 3, 4]);
    await v1Db.insert('songs', {
      'id': 'legacy-1',
      'title': 'Eski Şarkı',
      'artist': 'Sanatçı',
      'album': 'Albüm',
      'file_path': mp3File.path,
      'file_name': 'legacy.mp3',
      'duration_ms': 180000,
      'cover_path': null,
      'content_hash': 'hash-legacy-1',
      'added_at': DateTime.now().millisecondsSinceEpoch,
      'artwork_index': 0,
      'is_favorite': 0,
      'play_count': 0,
    });
    await v1Db.close();

    // 2. Open with v2 LibraryDatabase + PlaylistRepositoryImpl.
    final db = LibraryDatabase(
      factory: databaseFactoryFfi,
      customDatabasePath: dbPath,
    );
    final storage = AudioStorageService(rootDirectoryProvider: () async => tempDir);
    final playlistRepo = PlaylistRepositoryImpl(database: db, storage: storage);

    final songs = await db.fetchAllSongs();
    expect(songs, hasLength(1));
    expect(songs.first.id, 'legacy-1');
    expect(songs.first.title, 'Eski Şarkı');

    // 3. Verify newly migrated playlist tables accept inserts referencing v1 song.
    final pl = await playlistRepo.createPlaylist('Gece Listesi');
    final addResult = await playlistRepo.addSongsToPlaylist(
      playlistId: pl.id,
      songIds: ['legacy-1'],
    );
    expect(addResult.addedCount, 1);

    final loaded = await playlistRepo.getAllPlaylists();
    expect(loaded, hasLength(1));
    expect(loaded.first.songs.map((s) => s.id), ['legacy-1']);

    await db.close();
  });

  test(
    'supports playlist create, duplicate prevention, ordered remove, restart persistence, missing file flag, and safe delete',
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
      final playlistRepo = PlaylistRepositoryImpl(
        database: db,
        storage: storage,
      );

      // Import 3 songs into the main library.
      final imported = await libraryRepo.importFiles([
        _dummyMp3('01_ilk.mp3', 1),
        _dummyMp3('02_ikinci.mp3', 2),
        _dummyMp3('03_ucuncu.mp3', 3),
      ]);
      expect(imported.addedCount, 3);
      final songA = imported.addedSongs[0];
      final songB = imported.addedSongs[1];
      final songC = imported.addedSongs[2];

      // Empty or whitespace playlist name must be rejected.
      expect(
        () => playlistRepo.createPlaylist('   '),
        throwsA(isA<AppException>()),
      );

      // Create playlist and add songs in order.
      final created = await playlistRepo.createPlaylist('  Yolculuk  ');
      expect(created.name, 'Yolculuk');

      final firstAdd = await playlistRepo.addSongsToPlaylist(
        playlistId: created.id,
        songIds: [songA.id, songB.id, songC.id],
      );
      expect(firstAdd.addedCount, 3);
      expect(firstAdd.duplicateCount, 0);

      // Attempting to re-add duplicates is blocked by both check & UNIQUE constraint.
      final duplicateAdd = await playlistRepo.addSongsToPlaylist(
        playlistId: created.id,
        songIds: [songB.id, songC.id],
      );
      expect(duplicateAdd.addedCount, 0);
      expect(duplicateAdd.duplicateCount, 2);

      // Remove middle track -> remaining order preserved, main library keeps all 3.
      await playlistRepo.removeSongFromPlaylist(
        playlistId: created.id,
        songId: songB.id,
      );
      expect(await libraryRepo.getAllSongs(), hasLength(3));

      // Simulate missing file on disk for songC.
      await File(songC.filePath).delete();

      // Simulate app restart (close + reopen database).
      await db.close();
      final restartedDb = LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      );
      final restartedPlaylistRepo = PlaylistRepositoryImpl(
        database: restartedDb,
        storage: storage,
      );

      final reloaded = await restartedPlaylistRepo.getAllPlaylists();
      expect(reloaded, hasLength(1));
      expect(reloaded.first.name, 'Yolculuk');
      expect(
        reloaded.first.songs.map((s) => s.id).toList(),
        [songA.id, songC.id],
      );
      expect(reloaded.first.songs[0].isMissingFile, isFalse);
      expect(reloaded.first.songs[1].isMissingFile, isTrue);

      // Deleting playlist removes playlist & playlist_tracks but keeps main songs.
      await restartedPlaylistRepo.deletePlaylist(created.id);
      expect(await restartedPlaylistRepo.getAllPlaylists(), isEmpty);
      expect(await restartedDb.fetchAllSongs(), hasLength(3));

      await restartedDb.close();
    },
  );
}
