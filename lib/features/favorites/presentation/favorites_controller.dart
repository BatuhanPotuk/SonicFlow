import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../library/domain/song.dart';
import '../domain/favorites_repository.dart';

/// Centralized single source of truth for SonicFlow's Favorites state.
///
/// Shared across Home, Library, Playlist Detail, Favorites screen, Mini Player,
/// and Now Playing so toggling a heart anywhere updates every surface instantly
/// without ever mutating or interrupting the active playback queue.
class FavoritesController extends ChangeNotifier {
  FavoritesController({required this.repository});

  final FavoritesRepository repository;

  List<Song> _favoriteSongs = const [];
  Set<String> _favoriteIds = const {};
  final Set<String> _inFlightSongIds = <String>{};
  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;

  List<Song> get favoriteSongs => _favoriteSongs;
  Set<String> get favoriteIds => _favoriteIds;
  int get count => _favoriteSongs.length;
  bool get isEmpty => _favoriteSongs.isEmpty;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Total duration across all favorite songs.
  Duration get totalDuration => _favoriteSongs.fold(
        Duration.zero,
        (sum, song) => sum + song.duration,
      );

  /// O(1) favorite check for list rows, Mini Player, and Now Playing.
  bool isFavorite(String songId) => _favoriteIds.contains(songId);

  /// Loads all persisted favorite songs from SQLite.
  Future<void> loadFavorites({bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      _notifySafely();
    }

    try {
      final loaded = await repository.getFavoriteSongs();
      _setFavorites(loaded);
      _errorMessage = null;
    } on AppException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Favoriler yüklenirken bir hata oluştu.';
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  /// Adds [song] to favorites if not already present (duplicate-safe).
  ///
  /// Returns `true` if newly added, `false` if already favorited or failed.
  Future<bool> addFavorite(Song song) async {
    if (_favoriteIds.contains(song.id) || !_inFlightSongIds.add(song.id)) {
      return false;
    }
    try {
      final added = await repository.addFavorite(song.id);
      final refreshed = await repository.getFavoriteSongs();
      _setFavorites(refreshed);
      _errorMessage = null;
      _notifySafely();
      return added;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
      return false;
    } catch (_) {
      _errorMessage = 'Şarkı favorilere eklenemedi.';
      _notifySafely();
      return false;
    } finally {
      _inFlightSongIds.remove(song.id);
    }
  }

  /// Removes [songId] from favorites. Does NOT modify or interrupt playback.
  Future<bool> removeFavorite(String songId) async {
    if (!_favoriteIds.contains(songId) || !_inFlightSongIds.add(songId)) {
      return false;
    }
    try {
      final removed = await repository.removeFavorite(songId);
      final refreshed = await repository.getFavoriteSongs();
      _setFavorites(refreshed);
      _errorMessage = null;
      _notifySafely();
      return removed;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
      return false;
    } catch (_) {
      _errorMessage = 'Şarkı favorilerden çıkarılamadı.';
      _notifySafely();
      return false;
    } finally {
      _inFlightSongIds.remove(songId);
    }
  }

  /// Atomically toggles [song]'s favorite state and returns the new state
  /// (`true` = now in favorites, `false` = removed, `null` = ignored/failed).
  Future<bool?> toggleFavorite(Song song) async {
    if (!_inFlightSongIds.add(song.id)) return null;
    try {
      final nowFavorite = await repository.toggleFavorite(song.id);
      final refreshed = await repository.getFavoriteSongs();
      _setFavorites(refreshed);
      _errorMessage = null;
      _notifySafely();
      return nowFavorite;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
      return null;
    } catch (_) {
      _errorMessage = 'Favori durumu güncellenemedi.';
      _notifySafely();
      return null;
    } finally {
      _inFlightSongIds.remove(song.id);
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notifySafely();
  }

  void _setFavorites(List<Song> songs) {
    _favoriteSongs = List.unmodifiable(songs);
    _favoriteIds = Set.unmodifiable(songs.map((s) => s.id));
  }

  void _notifySafely() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
