import 'package:flutter/foundation.dart';

import '../../library/data/local/library_database.dart';
import '../../library/data/services/audio_storage_service.dart';
import '../../library/domain/song.dart';
import '../domain/favorites_repository.dart';

/// Persistent [FavoritesRepository] backed by SonicFlow's single SQLite
/// [LibraryDatabase] (`favorites` table with `UNIQUE(song_id)` and cascade FK).
class FavoritesRepositoryImpl implements FavoritesRepository {
  FavoritesRepositoryImpl({
    required this.database,
    AudioStorageService? storage,
  }) : _storage = storage ?? AudioStorageService();

  final LibraryDatabase database;
  final AudioStorageService _storage;

  @override
  Future<List<Song>> getFavoriteSongs() async {
    if (kIsWeb) return const [];

    final stored = await database.fetchFavoriteSongs();
    final verified = <Song>[];
    for (final song in stored) {
      final exists = await _storage.fileExists(song.filePath);
      final hasCover =
          song.coverPath != null && await _storage.fileExists(song.coverPath!);
      verified.add(
        song.copyWith(
          isFavorite: true,
          isMissingFile: !exists,
          clearCoverPath: song.coverPath != null && !hasCover,
        ),
      );
    }
    return List.unmodifiable(verified);
  }

  @override
  Future<bool> addFavorite(String songId) async {
    if (kIsWeb) return false;
    return database.addFavorite(songId: songId, now: DateTime.now());
  }

  @override
  Future<bool> removeFavorite(String songId) async {
    if (kIsWeb) return false;
    return database.removeFavorite(songId);
  }

  @override
  Future<bool> toggleFavorite(String songId) async {
    if (kIsWeb) return false;
    return database.toggleFavorite(songId: songId, now: DateTime.now());
  }
}
