import 'import_result.dart';
import 'picked_audio_file.dart';
import 'song.dart';

/// Contract for SonicFlow's persistent music library operations.
abstract interface class LibraryRepository {
  /// Loads all persisted songs ordered from newest to oldest and flags any
  /// entries whose backing audio file is missing on disk.
  Future<List<Song>> getAllSongs();

  /// Opens the platform MP3 file picker and imports selected files persistently.
  Future<ImportResult> pickAndImportMp3Files();

  /// Imports already-selected [files] into permanent storage and the database.
  Future<ImportResult> importFiles(List<PickedAudioFile> files);

  /// Verifies that the audio file backing [song] still exists on disk.
  Future<bool> fileExists(Song song);

  /// Removes [song] from the database and deletes its app-managed local files.
  Future<void> deleteSong(Song song);

  /// Releases database resources when the repository is no longer needed.
  Future<void> close();
}
