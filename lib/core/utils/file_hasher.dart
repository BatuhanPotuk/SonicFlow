import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Streaming SHA-256 helper so large MP3 files are never buffered wholly in RAM.
abstract final class FileHasher {
  /// Computes the hex SHA-256 digest of [stream].
  static Future<String> hashStream(Stream<List<int>> stream) async {
    final digest = await sha256.bind(stream).first;
    return digest.toString();
  }

  /// Computes the hex SHA-256 digest of [file] using streaming I/O.
  static Future<String> hashFile(File file) => hashStream(file.openRead());
}
