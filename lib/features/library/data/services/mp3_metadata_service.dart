import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../../../../core/utils/file_name_formatter.dart';

/// Parsed, fallback-safe metadata extracted from an MP3 file.
class ParsedAudioMetadata {
  const ParsedAudioMetadata({
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    this.coverBytes,
    this.coverMimeType,
  });

  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final Uint8List? coverBytes;
  final String? coverMimeType;
}

/// Reads ID3 metadata and embedded artwork from MP3 files without crashing on
/// missing, partial, or malformed tags.
class Mp3MetadataService {
  const Mp3MetadataService({this.useIsolate = true});

  /// Offloads synchronous file tag parsing off the UI isolate in production.
  final bool useIsolate;

  Future<ParsedAudioMetadata> extract({
    required File file,
    required String originalFileName,
  }) async {
    final path = file.path;
    try {
      if (useIsolate) {
        return await Isolate.run(
          () => _parseSync(path: path, originalFileName: originalFileName),
        );
      }
      return _parseSync(path: path, originalFileName: originalFileName);
    } catch (_) {
      return _fallback(originalFileName);
    }
  }

  static ParsedAudioMetadata _parseSync({
    required String path,
    required String originalFileName,
  }) {
    try {
      final metadata = readMetadata(File(path), getImage: true);
      final title = FileNameFormatter.normalizeOrFallback(
        metadata.title,
        FileNameFormatter.titleFromFileName(originalFileName),
      );
      final artist = FileNameFormatter.normalizeOrFallback(
        metadata.artist,
        FileNameFormatter.unknownArtist,
      );
      final album = FileNameFormatter.normalizeOrFallback(
        metadata.album,
        FileNameFormatter.unknownAlbum,
      );
      final duration = _sanitizeDuration(metadata.duration);

      Uint8List? coverBytes;
      String? coverMimeType;
      if (metadata.pictures.isNotEmpty) {
        final picture = metadata.pictures.firstWhere(
          (item) => item.pictureType == PictureType.coverFront,
          orElse: () => metadata.pictures.first,
        );
        if (picture.bytes.isNotEmpty) {
          coverBytes = picture.bytes;
          coverMimeType = picture.mimetype;
        }
      }

      return ParsedAudioMetadata(
        title: title,
        artist: artist,
        album: album,
        duration: duration,
        coverBytes: coverBytes,
        coverMimeType: coverMimeType,
      );
    } catch (_) {
      return _fallback(originalFileName);
    }
  }

  static Duration _sanitizeDuration(Duration? duration) {
    if (duration == null || duration.isNegative) return Duration.zero;
    return duration;
  }

  static ParsedAudioMetadata _fallback(String originalFileName) {
    return ParsedAudioMetadata(
      title: FileNameFormatter.titleFromFileName(originalFileName),
      artist: FileNameFormatter.unknownArtist,
      album: FileNameFormatter.unknownAlbum,
      duration: Duration.zero,
    );
  }
}
