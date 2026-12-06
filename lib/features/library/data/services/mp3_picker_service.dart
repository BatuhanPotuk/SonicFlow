import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/file_name_formatter.dart';
import '../../domain/picked_audio_file.dart';

/// Abstraction over the system MP3 file picker for clean testing and DI.
abstract interface class AudioFilePicker {
  /// Returns selected files, or an empty list if the user cancelled.
  Future<List<PickedAudioFile>> pickMp3Files();

  /// Best-effort cleanup of any temporary files created by the picker plugin.
  Future<void> clearTemporaryFiles();
}

/// System file picker powered by `file_picker` (Android SAF / native picker).
///
/// Requires zero broad storage permissions on Android 10–16+.
class Mp3PickerService implements AudioFilePicker {
  const Mp3PickerService();

  @override
  Future<List<PickedAudioFile>> pickMp3Files() async {
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'MP3 Dosyası Seç',
        type: FileType.custom,
        allowedExtensions: const [FileNameFormatter.mp3Extension],
      );

      if (files.isEmpty) return const [];

      return files
          .map(
            (file) => PickedAudioFile(
              name: file.name,
              extension: file.extension,
              size: file.lengthSync(),
              sourcePath: file.path,
              openRead: file.readAsByteStream,
            ),
          )
          .toList(growable: false);
    } on PlatformException catch (error) {
      throw FileImportException(
        'Dosya seçici açılamadı: ${error.message ?? error.code}',
        cause: error,
      );
    } catch (error) {
      throw FileImportException(
        'MP3 dosyası seçilirken beklenmeyen bir hata oluştu.',
        cause: error,
      );
    }
  }

  @override
  Future<void> clearTemporaryFiles() async {
    if (kIsWeb) return;
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (_) {
      // Best-effort cleanup; never fail a completed import because of temp cache.
    }
  }
}
