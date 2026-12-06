import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/picked_audio_file.dart';

/// Result of staging a streamed MP3 file onto permanent local storage.
class StagedAudioFile {
  const StagedAudioFile({
    required this.tempFile,
    required this.contentHash,
    required this.byteLength,
  });

  final File tempFile;
  final String contentHash;
  final int byteLength;
}

/// Manages SonicFlow's app-private permanent audio and cover directories.
///
/// Copies picked files via chunked streaming so Android temporary SAF/cache
/// paths never expire across app restarts and large MP3s never spike RAM.
class AudioStorageService {
  AudioStorageService({Future<Directory> Function()? rootDirectoryProvider})
      : _rootDirectoryProvider =
            rootDirectoryProvider ?? getApplicationDocumentsDirectory;

  static const String _audioFolderName = 'sonicflow_audio';
  static const String _coverFolderName = 'sonicflow_covers';

  final Future<Directory> Function() _rootDirectoryProvider;

  Future<Directory> _ensureSubdirectory(String folderName) async {
    try {
      final root = await _rootDirectoryProvider();
      final dir = Directory(p.join(root.path, folderName));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (error) {
      throw AudioStorageException(
        'Uygulama depolama klasörü oluşturulamadı.',
        cause: error,
      );
    }
  }

  /// Streams [pickedFile] to a temporary file inside the app audio directory
  /// while computing its SHA-256 content hash in a single pass.
  Future<StagedAudioFile> stageAndHash(PickedAudioFile pickedFile) async {
    final audioDir = await _ensureSubdirectory(_audioFolderName);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final tempFile = File(p.join(audioDir.path, '.staging_$stamp.mp3'));

    IOSink? ioSink;
    try {
      ioSink = tempFile.openWrite();
      final digestSink = _SingleDigestSink();
      final hashSink = sha256.startChunkedConversion(digestSink);
      var totalBytes = 0;

      await for (final chunk in pickedFile.openRead()) {
        if (chunk.isEmpty) continue;
        totalBytes += chunk.length;
        ioSink.add(chunk);
        hashSink.add(chunk);
      }

      await ioSink.flush();
      await ioSink.close();
      ioSink = null;
      hashSink.close();

      if (totalBytes <= 0) {
        await deleteIfExists(tempFile.path);
        throw const AudioStorageException('Seçilen MP3 dosyası boş veya bozuk.');
      }

      return StagedAudioFile(
        tempFile: tempFile,
        contentHash: digestSink.digest.toString(),
        byteLength: totalBytes,
      );
    } catch (error) {
      await _safeClose(ioSink);
      await deleteIfExists(tempFile.path);
      if (error is AudioStorageException) rethrow;
      throw AudioStorageException(
        'MP3 dosyası okunamadı veya kopyalanamadı.',
        cause: error,
      );
    }
  }

  /// Moves a [staged] file to its deterministic permanent path keyed by hash.
  Future<File> commitAudioFile(StagedAudioFile staged) async {
    try {
      final audioDir = await _ensureSubdirectory(_audioFolderName);
      final targetPath = p.join(audioDir.path, '${staged.contentHash}.mp3');
      final targetFile = File(targetPath);

      if (await targetFile.exists()) {
        await deleteIfExists(staged.tempFile.path);
        return targetFile;
      }

      return await staged.tempFile.rename(targetPath);
    } catch (error) {
      await deleteIfExists(staged.tempFile.path);
      throw AudioStorageException(
        'MP3 dosyası kalıcı alana taşınamadı.',
        cause: error,
      );
    }
  }

  /// Saves embedded album cover [bytes] into app-private cover storage.
  Future<String?> saveCoverImage({
    required String contentHash,
    required List<int> bytes,
    String? mimeType,
  }) async {
    if (bytes.isEmpty) return null;

    try {
      final coverDir = await _ensureSubdirectory(_coverFolderName);
      final ext = _extensionForMime(mimeType);
      final targetPath = p.join(coverDir.path, '$contentHash.$ext');
      final coverFile = File(targetPath);
      await coverFile.writeAsBytes(bytes, flush: true);
      return targetPath;
    } catch (_) {
      // Cover extraction failure should never block importing the audio track.
      return null;
    }
  }

  /// Returns `true` when [filePath] is non-empty and exists on disk.
  Future<bool> fileExists(String filePath) async {
    if (filePath.trim().isEmpty) return false;
    try {
      return await File(filePath).exists();
    } catch (_) {
      return false;
    }
  }

  /// Deletes the file at [filePath] if it exists; ignores missing files.
  Future<void> deleteIfExists(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return;
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  String _extensionForMime(String? mimeType) {
    final normalized = mimeType?.toLowerCase() ?? '';
    if (normalized.contains('png')) return 'png';
    if (normalized.contains('webp')) return 'webp';
    return 'jpg';
  }

  Future<void> _safeClose(IOSink? sink) async {
    if (sink == null) return;
    try {
      await sink.close();
    } catch (_) {
      // Ignore secondary errors while rolling back.
    }
  }
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? _digest;

  Digest get digest {
    final value = _digest;
    if (value == null) {
      throw StateError('SHA-256 digest was not finalized.');
    }
    return value;
  }

  @override
  void add(Digest data) => _digest = data;

  @override
  void close() {}
}
