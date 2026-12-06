import 'song.dart';

/// Structured outcome of an MP3 import operation.
class ImportResult {
  const ImportResult({
    this.addedSongs = const [],
    this.duplicateCount = 0,
    this.unsupportedCount = 0,
    this.failedCount = 0,
    this.cancelled = false,
  });

  const ImportResult.cancelled() : this(cancelled: true);

  final List<Song> addedSongs;
  final int duplicateCount;
  final int unsupportedCount;
  final int failedCount;
  final bool cancelled;

  int get addedCount => addedSongs.length;

  bool get hasAnyOutcome =>
      addedCount > 0 ||
      duplicateCount > 0 ||
      unsupportedCount > 0 ||
      failedCount > 0;

  /// Human-readable Turkish status message for SnackBar feedback, or `null`
  /// when the user cancelled the picker without selecting files.
  String? toFeedbackMessage() {
    if (cancelled || !hasAnyOutcome) return null;

    final parts = <String>[];
    if (addedCount > 0) {
      parts.add('$addedCount şarkı kütüphaneye eklendi');
    }
    if (duplicateCount > 0) {
      parts.add('$duplicateCount şarkı zaten mevcut');
    }
    if (unsupportedCount > 0) {
      parts.add('$unsupportedCount desteklenmeyen dosya atlandı');
    }
    if (failedCount > 0) {
      parts.add('$failedCount dosya içe aktarılamadı');
    }
    return '${parts.join(' · ')}.';
  }
}
