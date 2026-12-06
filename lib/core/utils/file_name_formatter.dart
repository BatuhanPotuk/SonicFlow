import 'package:path/path.dart' as p;

/// Utilities for validating MP3 filenames and deriving readable fallback titles.
abstract final class FileNameFormatter {
  static const String mp3Extension = 'mp3';
  static const String unknownArtist = 'Bilinmeyen Sanatçı';
  static const String unknownAlbum = 'Bilinmeyen Albüm';

  /// Returns `true` when [fileName] or [extension] represents an `.mp3` file.
  static bool isMp3({required String fileName, String? extension}) {
    final ext = (extension ?? _rawExtension(fileName)).trim().toLowerCase();
    return ext == mp3Extension;
  }

  /// Derives a clean, human-readable track title from [fileName] when ID3 title
  /// metadata is absent or empty.
  static String titleFromFileName(String fileName) {
    final baseName = p.basenameWithoutExtension(fileName).trim();
    if (baseName.isEmpty) {
      return 'Adsız Şarkı';
    }

    final cleaned = baseName
        .replaceAll(RegExp(r'[_]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return cleaned.isEmpty ? 'Adsız Şarkı' : cleaned;
  }

  /// Normalizes a metadata string, returning [fallback] if null or blank.
  static String normalizeOrFallback(String? value, String fallback) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? fallback : trimmed;
  }

  static String _rawExtension(String fileName) {
    final ext = p.extension(fileName);
    return ext.startsWith('.') ? ext.substring(1) : ext;
  }
}
