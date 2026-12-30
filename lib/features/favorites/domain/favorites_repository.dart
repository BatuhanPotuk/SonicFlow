import '../../library/domain/song.dart';

/// Persistence contract for SonicFlow's Favorites system.
abstract interface class FavoritesRepository {
  /// Returns all favorite songs ordered from most recently favorited to oldest.
  Future<List<Song>> getFavoriteSongs();

  /// Adds [songId] to favorites. Returns `true` if newly added, `false` if
  /// already present (duplicate-safe).
  Future<bool> addFavorite(String songId);

  /// Removes [songId] from favorites. Returns `true` if a record was removed.
  Future<bool> removeFavorite(String songId);

  /// Toggles favorite status for [songId] and returns the new state (`true` if
  /// now favorited, `false` if removed).
  Future<bool> toggleFavorite(String songId);
}
