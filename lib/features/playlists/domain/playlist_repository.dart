import 'playlist.dart';

/// Contract for SonicFlow's persistent playlist storage operations.
abstract interface class PlaylistRepository {
  /// Returns all persisted playlists with ordered tracks and verified file status.
  Future<List<Playlist>> getAllPlaylists();

  /// Creates and persists a new playlist with [name].
  Future<Playlist> createPlaylist(String name);

  /// Permanently deletes the playlist matching [playlistId] (without deleting
  /// songs from the main library).
  Future<void> deletePlaylist(String playlistId);

  /// Appends [songIds] to [playlistId] while skipping duplicates.
  Future<PlaylistAddResult> addSongsToPlaylist({
    required String playlistId,
    required List<String> songIds,
  });

  /// Removes [songId] from [playlistId] and compacts remaining track positions.
  Future<void> removeSongFromPlaylist({
    required String playlistId,
    required String songId,
  });
}
