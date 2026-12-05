/// Immutable song model shared by home, library and player surfaces.
///
/// Day 2–UI refinement feeds it with local sample tracks and cover assets;
/// real on-device MP3 metadata is mapped into this model from Day 3–4 onwards.
class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.artworkIndex,
    this.coverAsset,
    this.isFavorite = false,
    this.playCount = 0,
    this.addedDaysAgo = 0,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final Duration duration;

  /// Fallback palette index used when no album cover is available.
  final int artworkIndex;

  /// Local asset path for the album cover artwork (optional).
  final String? coverAsset;

  final bool isFavorite;
  final int playCount;
  final int addedDaysAgo;
}
