/// Immutable song model shared by home, library, database and player surfaces.
class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.artworkIndex,
    this.filePath = '',
    this.fileName = '',
    this.coverPath,
    this.coverAsset,
    this.contentHash = '',
    this.addedAt,
    this.isFavorite = false,
    this.playCount = 0,
    this.addedDaysAgo = 0,
    this.isMissingFile = false,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final Duration duration;

  /// Fallback accent index used when no album cover is available.
  final int artworkIndex;

  /// Permanent local filesystem path of the stored MP3 file.
  final String filePath;

  /// Original file name (e.g. `track.mp3`).
  final String fileName;

  /// Permanent local filesystem path of the extracted embedded cover art.
  final String? coverPath;

  /// Optional bundled asset path (used only by sample fixtures/tests).
  final String? coverAsset;

  /// SHA-256 content hash used to prevent duplicate imports.
  final String contentHash;

  /// Timestamp when this song was imported into SonicFlow.
  final DateTime? addedAt;

  final bool isFavorite;
  final int playCount;
  final int addedDaysAgo;

  /// Runtime flag indicating that the backing audio file could not be found.
  final bool isMissingFile;

  Song copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    int? artworkIndex,
    String? filePath,
    String? fileName,
    String? coverPath,
    bool clearCoverPath = false,
    String? coverAsset,
    String? contentHash,
    DateTime? addedAt,
    bool? isFavorite,
    int? playCount,
    int? addedDaysAgo,
    bool? isMissingFile,
  }) {
    return Song(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      duration: duration ?? this.duration,
      artworkIndex: artworkIndex ?? this.artworkIndex,
      filePath: filePath ?? this.filePath,
      fileName: fileName ?? this.fileName,
      coverPath: clearCoverPath ? null : (coverPath ?? this.coverPath),
      coverAsset: coverAsset ?? this.coverAsset,
      contentHash: contentHash ?? this.contentHash,
      addedAt: addedAt ?? this.addedAt,
      isFavorite: isFavorite ?? this.isFavorite,
      playCount: playCount ?? this.playCount,
      addedDaysAgo: addedDaysAgo ?? this.addedDaysAgo,
      isMissingFile: isMissingFile ?? this.isMissingFile,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'file_path': filePath,
      'file_name': fileName,
      'duration_ms': duration.inMilliseconds,
      'cover_path': coverPath,
      'content_hash': contentHash,
      'added_at': (addedAt ?? DateTime.now()).millisecondsSinceEpoch,
      'artwork_index': artworkIndex,
      'is_favorite': isFavorite ? 1 : 0,
      'play_count': playCount,
    };
  }

  factory Song.fromDbMap(
    Map<String, Object?> map, {
    bool isMissingFile = false,
  }) {
    final addedAtMs = (map['added_at'] as int?) ?? 0;
    final addedAt = addedAtMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(addedAtMs)
        : null;
    final daysAgo = addedAt == null
        ? 0
        : DateTime.now().difference(addedAt).inDays.clamp(0, 99999);

    return Song(
      id: map['id'] as String,
      title: map['title'] as String,
      artist: map['artist'] as String,
      album: map['album'] as String,
      filePath: map['file_path'] as String,
      fileName: map['file_name'] as String,
      duration: Duration(milliseconds: (map['duration_ms'] as int?) ?? 0),
      coverPath: map['cover_path'] as String?,
      contentHash: map['content_hash'] as String,
      addedAt: addedAt,
      artworkIndex: (map['artwork_index'] as int?) ?? 0,
      isFavorite: ((map['is_favorite'] as int?) ?? 0) == 1,
      playCount: (map['play_count'] as int?) ?? 0,
      addedDaysAgo: daysAgo,
      isMissingFile: isMissingFile,
    );
  }
}
