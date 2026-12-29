import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../library/data/local/library_database.dart';
import '../../library/data/services/audio_storage_service.dart';
import '../../library/domain/song.dart';
import '../domain/playlist.dart';
import '../domain/playlist_repository.dart';

/// Persistent [PlaylistRepository] backed by SonicFlow's shared SQLite
/// [LibraryDatabase] (schema v2) and local file existence verification.
class PlaylistRepositoryImpl implements PlaylistRepository {
  PlaylistRepositoryImpl({
    required this.database,
    AudioStorageService? storage,
  }) : _storage = storage ?? AudioStorageService();

  static int _idSequence = 0;

  final LibraryDatabase database;
  final AudioStorageService _storage;

  @override
  Future<List<Playlist>> getAllPlaylists() async {
    if (kIsWeb) return const [];

    final stored = await database.fetchAllPlaylistsWithSongs();
    final verified = <Playlist>[];
    for (final playlist in stored) {
      final checkedSongs = <Song>[];
      for (final song in playlist.songs) {
        final exists = await _storage.fileExists(song.filePath);
        final hasCover = song.coverPath != null &&
            await _storage.fileExists(song.coverPath!);
        checkedSongs.add(
          song.copyWith(
            isMissingFile: !exists,
            clearCoverPath: song.coverPath != null && !hasCover,
          ),
        );
      }
      verified.add(
        playlist.copyWith(songs: List.unmodifiable(checkedSongs)),
      );
    }
    return List.unmodifiable(verified);
  }

  @override
  Future<Playlist> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const AppException('Playlist adı boş olamaz.');
    }

    final now = DateTime.now();
    final id = 'pl_${now.microsecondsSinceEpoch}_${++_idSequence}';
    if (!kIsWeb) {
      await database.insertPlaylist(id: id, name: trimmed, now: now);
    }

    return Playlist(
      id: id,
      name: trimmed,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> deletePlaylist(String playlistId) async {
    if (kIsWeb) return;
    await database.deletePlaylist(playlistId);
  }

  @override
  Future<PlaylistAddResult> addSongsToPlaylist({
    required String playlistId,
    required List<String> songIds,
  }) async {
    if (kIsWeb || songIds.isEmpty) {
      return const PlaylistAddResult(addedCount: 0, duplicateCount: 0);
    }
    return database.addSongsToPlaylist(
      playlistId: playlistId,
      songIds: songIds,
      now: DateTime.now(),
    );
  }

  @override
  Future<void> removeSongFromPlaylist({
    required String playlistId,
    required String songId,
  }) async {
    if (kIsWeb) return;
    await database.removeSongFromPlaylist(
      playlistId: playlistId,
      songId: songId,
      now: DateTime.now(),
    );
  }
}
