/// Platform-neutral representation of a file returned by the system picker.
///
/// Streaming via [openRead] works for Android SAF `content://` URIs as well as
/// local files without buffering large MP3s into memory.
class PickedAudioFile {
  const PickedAudioFile({
    required this.name,
    required this.openRead,
    this.extension,
    this.size,
    this.sourcePath,
  });

  final String name;
  final String? extension;
  final int? size;
  final String? sourcePath;
  final Stream<List<int>> Function() openRead;
}
