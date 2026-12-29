import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/file_name_formatter.dart';
import '../domain/import_result.dart';
import '../domain/library_repository.dart';
import '../domain/picked_audio_file.dart';
import '../domain/song.dart';
import 'local/library_database.dart';
import 'services/audio_storage_service.dart';
import 'services/mp3_metadata_service.dart';
import 'services/mp3_picker_service.dart';

/// Default persistent [LibraryRepository] coordinating SAF file picking,
/// streaming local storage, ID3 metadata extraction, and SQLite persistence.
class LibraryRepositoryImpl implements LibraryRepository {
  LibraryRepositoryImpl({
    LibraryDatabase? database,
    AudioFilePicker? picker,
    AudioStorageService? storage,
    Mp3MetadataService? metadataService,
  })  : _database = database ?? LibraryDatabase(),
        _picker = picker ?? const Mp3PickerService(),
        _storage = storage ?? AudioStorageService(),
        _metadataService = metadataService ?? const Mp3MetadataService();

  final LibraryDatabase _database;
  final AudioFilePicker _picker;
  final AudioStorageService _storage;
  final Mp3MetadataService _metadataService;

  /// Exposes the shared SQLite handle so playlists reuse the single database
  /// connection without creating a second database file.
  LibraryDatabase get database => _database;

  @override
  Future<List<Song>> getAllSongs() async {
    if (kIsWeb) return const [];

    final stored = await _database.fetchAllSongs();
    final verified = <Song>[];
    for (final song in stored) {
      final exists = await _storage.fileExists(song.filePath);
      final hasCover =
          song.coverPath != null && await _storage.fileExists(song.coverPath!);
      verified.add(
        song.copyWith(
          isMissingFile: !exists,
          clearCoverPath: song.coverPath != null && !hasCover,
        ),
      );
    }
    return verified;
  }

  @override
  Future<ImportResult> pickAndImportMp3Files() async {
    if (kIsWeb) {
      throw const FileImportException(
        'Kalıcı MP3 içe aktarma yalnızca Android/yerel cihazlarda desteklenir.',
      );
    }

    final picked = await _picker.pickMp3Files();
    if (picked.isEmpty) {
      return const ImportResult.cancelled();
    }

    try {
      return await importFiles(picked);
    } finally {
      await _picker.clearTemporaryFiles();
    }
  }

  @override
  Future<ImportResult> importFiles(List<PickedAudioFile> files) async {
    if (files.isEmpty) return const ImportResult.cancelled();

    final addedSongs = <Song>[];
    final seenHashesInBatch = <String>{};
    var duplicateCount = 0;
    var unsupportedCount = 0;
    var failedCount = 0;

    for (final picked in files) {
      if (!FileNameFormatter.isMp3(
        fileName: picked.name,
        extension: picked.extension,
      )) {
        unsupportedCount++;
        continue;
      }

      if (picked.size != null && picked.size! <= 0) {
        failedCount++;
        continue;
      }

      StagedAudioFile? staged;
      String? committedAudioPath;
      String? savedCoverPath;

      try {
        staged = await _storage.stageAndHash(picked);
        final hash = staged.contentHash;

        if (!seenHashesInBatch.add(hash)) {
          await _storage.deleteIfExists(staged.tempFile.path);
          duplicateCount++;
          continue;
        }

        final existing = await _database.findByContentHash(hash);
        if (existing != null) {
          final existingPresent = await _storage.fileExists(existing.filePath);
          if (existingPresent) {
            await _storage.deleteIfExists(staged.tempFile.path);
            duplicateCount++;
            continue;
          }

          // Existing DB record lost its file on disk: repair file quietly.
          final repairedFile = await _storage.commitAudioFile(staged);
          final parsed = await _metadataService.extract(
            file: repairedFile,
            originalFileName: picked.name,
          );
          final repairedCover = parsed.coverBytes == null
              ? existing.coverPath
              : await _storage.saveCoverImage(
                  contentHash: hash,
                  bytes: parsed.coverBytes!,
                  mimeType: parsed.coverMimeType,
                );
          await _database.updateFilePaths(
            id: existing.id,
            filePath: repairedFile.path,
            coverPath: repairedCover,
          );
          addedSongs.add(
            existing.copyWith(
              filePath: repairedFile.path,
              coverPath: repairedCover,
              isMissingFile: false,
            ),
          );
          continue;
        }

        final permanentFile = await _storage.commitAudioFile(staged);
        committedAudioPath = permanentFile.path;

        final parsed = await _metadataService.extract(
          file: permanentFile,
          originalFileName: picked.name,
        );

        if (parsed.coverBytes != null) {
          savedCoverPath = await _storage.saveCoverImage(
            contentHash: hash,
            bytes: parsed.coverBytes!,
            mimeType: parsed.coverMimeType,
          );
        }

        final now = DateTime.now();
        final song = Song(
          id: hash.substring(0, 16),
          title: parsed.title,
          artist: parsed.artist,
          album: parsed.album,
          filePath: permanentFile.path,
          fileName: picked.name,
          duration: parsed.duration,
          coverPath: savedCoverPath,
          contentHash: hash,
          addedAt: now,
          artworkIndex: hash.codeUnitAt(0) % 8,
        );

        await _database.insertSong(song);
        addedSongs.add(song);
      } catch (_) {
        // Roll back any partially written files so storage stays clean.
        if (staged != null) {
          await _storage.deleteIfExists(staged.tempFile.path);
        }
        if (committedAudioPath != null) {
          await _storage.deleteIfExists(committedAudioPath);
        }
        if (savedCoverPath != null) {
          await _storage.deleteIfExists(savedCoverPath);
        }
        failedCount++;
      }
    }

    return ImportResult(
      addedSongs: addedSongs,
      duplicateCount: duplicateCount,
      unsupportedCount: unsupportedCount,
      failedCount: failedCount,
    );
  }

  @override
  Future<bool> fileExists(Song song) => _storage.fileExists(song.filePath);

  @override
  Future<void> deleteSong(Song song) async {
    await _database.deleteSong(song.id);
    await _storage.deleteIfExists(song.filePath);
    await _storage.deleteIfExists(song.coverPath);
  }

  @override
  Future<void> close() => _database.close();
}
