import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/import_result.dart';
import '../domain/library_repository.dart';
import '../domain/song.dart';

/// Outcome returned when selecting a song from the library.
enum SongSelectionStatus { selected, missingFile }

/// Holds and coordinates SonicFlow's persistent music library state.
///
/// Keeps all file import, persistence, and error-handling logic out of widgets.
class LibraryController extends ChangeNotifier {
  LibraryController({required this.repository});

  final LibraryRepository repository;

  List<Song> _songs = const [];
  Song? _selectedSong;
  bool _isLoading = false;
  bool _isImporting = false;
  String? _errorMessage;
  bool _disposed = false;

  List<Song> get songs => _songs;
  Song? get selectedSong => _selectedSong;
  bool get isLoading => _isLoading;
  bool get isImporting => _isImporting;
  String? get errorMessage => _errorMessage;
  bool get isEmpty => _songs.isEmpty;

  List<Song> get recentlyPlayed => _songs.take(6).toList(growable: false);

  List<Song> get favorites =>
      _songs.where((song) => song.isFavorite).toList(growable: false);

  List<Song> get recentlyAdded =>
      _songs.where((song) => song.addedDaysAgo <= 7).toList(growable: false);

  List<Song> get mostPlayed =>
      _songs.where((song) => song.playCount > 0).toList(growable: false);

  /// Loads all persisted songs from SQLite on app startup or refresh.
  Future<void> loadLibrary() async {
    _isLoading = true;
    _errorMessage = null;
    _notifySafely();

    try {
      final loaded = await repository.getAllSongs();
      _songs = List.unmodifiable(loaded);
      _syncSelectedSong();
    } on AppException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Müzik kütüphanesi yüklenirken bir hata oluştu.';
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  /// Opens the MP3 picker, persists selected files, and reloads the library.
  Future<ImportResult> importMp3Files() async {
    if (_isImporting) return const ImportResult.cancelled();

    _isImporting = true;
    _errorMessage = null;
    _notifySafely();

    try {
      final result = await repository.pickAndImportMp3Files();
      if (!result.cancelled && result.addedCount > 0) {
        final refreshed = await repository.getAllSongs();
        _songs = List.unmodifiable(refreshed);
        _selectedSong ??= result.addedSongs.first;
        _syncSelectedSong();
      }
      return result;
    } on AppException catch (error) {
      _errorMessage = error.message;
      return const ImportResult(failedCount: 1);
    } catch (_) {
      _errorMessage = 'MP3 dosyaları içe aktarılırken bir hata oluştu.';
      return const ImportResult(failedCount: 1);
    } finally {
      _isImporting = false;
      _notifySafely();
    }
  }

  /// Selects [song] for the Mini Player after confirming its file still exists.
  Future<SongSelectionStatus> selectSong(Song song) async {
    final exists = await repository.fileExists(song);
    if (!exists) {
      _songs = List.unmodifiable(
        _songs.map(
          (item) => item.id == song.id
              ? item.copyWith(isMissingFile: true)
              : item,
        ),
      );
      _notifySafely();
      return SongSelectionStatus.missingFile;
    }

    if (song.isMissingFile) {
      _songs = List.unmodifiable(
        _songs.map(
          (item) => item.id == song.id
              ? item.copyWith(isMissingFile: false)
              : item,
        ),
      );
    }

    _selectedSong = song.copyWith(isMissingFile: false);
    _notifySafely();
    return SongSelectionStatus.selected;
  }

  /// Removes [song] from SQLite and deletes its app-managed local files.
  Future<void> deleteSong(Song song) async {
    try {
      await repository.deleteSong(song);
      _songs = List.unmodifiable(
        _songs.where((item) => item.id != song.id),
      );
      if (_selectedSong?.id == song.id) {
        _selectedSong = _songs.isNotEmpty ? _songs.first : null;
      }
      _errorMessage = null;
      _notifySafely();
    } on AppException catch (error) {
      _errorMessage = error.message;
      _notifySafely();
    } catch (_) {
      _errorMessage = 'Şarkı kütüphaneden kaldırılamadı.';
      _notifySafely();
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notifySafely();
  }

  void _syncSelectedSong() {
    if (_songs.isEmpty) {
      _selectedSong = null;
      return;
    }
    final current = _selectedSong;
    if (current == null) {
      _selectedSong = _songs.first;
      return;
    }
    final match = _songs.where((item) => item.id == current.id).firstOrNull;
    _selectedSong = match ?? _songs.first;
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
