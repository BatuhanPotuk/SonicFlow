/// Base exception for recoverable domain and storage errors in SonicFlow.
class AppException implements Exception {
  const AppException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'AppException: $message';
}

/// Thrown when picking or validating an audio file fails.
class FileImportException extends AppException {
  const FileImportException(super.message, {super.cause});
}

/// Thrown when copying, verifying, or deleting local audio/cover files fails.
class AudioStorageException extends AppException {
  const AudioStorageException(super.message, {super.cause});
}

/// Thrown when reading from or writing to the local library database fails.
class LibraryDatabaseException extends AppException {
  const LibraryDatabaseException(super.message, {super.cause});
}

/// Thrown when loading, playing, or seeking an audio file fails.
class AudioPlaybackException extends AppException {
  const AudioPlaybackException(super.message, {super.cause});
}
