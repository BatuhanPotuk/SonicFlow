import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../library/domain/song.dart';
import '../domain/playlist.dart';
import '../domain/playlist_repository.dart';

/// Centralized state controller for SonicFlow's persistent playlists.
class PlaylistsController extends ChangeNotifier {
  PlaylistsController({required this.repository});

  final PlaylistRepository repository;

  List<Playlist> _playlists = const [];
  String _searchQuery = '';
  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;

  List<Playlist> get playlists => _playlists;
  String get searchQuery => _searchQuery;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  List<Playlist> get filteredPlaylists {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return _playlists;
    return _playlists
        .where((playlist) => playlist.name.toLowerCase().contains(query))
        .toList(growable: false);
  }

  Playlist? playlistById(String id) {
    for (final playlist in _playlists) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _notifySafely();
  }

  /// Loads all persisted playlists from SQLite.
  Future<void> loadPlaylists({bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      _notifySafely();
    }

    try {
      final loaded = await repository.getAllPlaylists();
      _playlists = List.unmodifiable(loaded);
      _errorMessage = null;
    } on AppException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Çalma listeleri yüklenirken bir hata oluştu.';
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  /// Creates a new playlist after validating [name]. Returns the created
  /// [Playlist] or `null` if validation/persistence fails.
  Future<Playlist?> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      _errorMessage = 'Playlist adı boş olamaz.';
      _notifySafely();
      return null;
    }

    try {
      final created = await repository.createPlaylist(trimmed);
      _playlists = List.unmodifiable([created, ..._playlists]);
      _errorMessage = null;
      _notifySafely();
      return created;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
      return null;
    } catch (_) {
      _errorMessage = 'Playlist oluşturulamadı.';
      _notifySafely();
      return null;
    }
  }

  /// Deletes the playlist matching [playlistId].
  Future<bool> deletePlaylist(String playlistId) async {
    try {
      await repository.deletePlaylist(playlistId);
      _playlists = List.unmodifiable(
        _playlists.where((item) => item.id != playlistId),
      );
      _errorMessage = null;
      _notifySafely();
      return true;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
      return false;
    } catch (_) {
      _errorMessage = 'Playlist silinemedi.';
      _notifySafely();
      return false;
    }
  }

  /// Adds one or more [songs] to [playlistId] while preventing duplicates.
  Future<PlaylistAddResult?> addSongs(
    String playlistId,
    List<Song> songs,
  ) async {
    if (songs.isEmpty) {
      return const PlaylistAddResult(addedCount: 0, duplicateCount: 0);
    }

    try {
      final result = await repository.addSongsToPlaylist(
        playlistId: playlistId,
        songIds: songs.map((s) => s.id).toList(growable: false),
      );
      await loadPlaylists(silent: true);
      return result;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
      return null;
    } catch (_) {
      _errorMessage = 'Şarkılar playliste eklenemedi.';
      _notifySafely();
      return null;
    }
  }

  /// Removes [songId] from [playlistId] and keeps the remaining track order intact.
  Future<bool> removeSong(String playlistId, String songId) async {
    try {
      await repository.removeSongFromPlaylist(
        playlistId: playlistId,
        songId: songId,
      );
      await loadPlaylists(silent: true);
      return true;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
      return false;
    } catch (_) {
      _errorMessage = 'Şarkı playlistten çıkarılamadı.';
      _notifySafely();
      return false;
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notifySafely();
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
