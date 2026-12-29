import '../../library/domain/song.dart';

/// Immutable user playlist containing ordered songs from SonicFlow's library.
class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.songs = const [],
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Song> songs;

  int get songCount => songs.length;
  bool get isEmpty => songs.isEmpty;

  Duration get totalDuration => songs.fold<Duration>(
        Duration.zero,
        (total, song) => total + song.duration,
      );

  /// Up to four cover preview songs (preferring tracks that have real artwork).
  List<Song> get coverSongs {
    final withArt = songs
        .where(
          (song) =>
              (song.coverPath != null && song.coverPath!.isNotEmpty) ||
              (song.coverAsset != null && song.coverAsset!.isNotEmpty),
        )
        .take(4)
        .toList(growable: false);
    if (withArt.isNotEmpty) return withArt;
    return songs.take(4).toList(growable: false);
  }

  bool containsSong(String songId) => songs.any((song) => song.id == songId);

  Playlist copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<Song>? songs,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      songs: songs ?? this.songs,
    );
  }

  factory Playlist.fromDbMap(
    Map<String, Object?> map, {
    List<Song> songs = const [],
  }) {
    final createdMs = (map['created_at'] as int?) ?? 0;
    final updatedMs = (map['updated_at'] as int?) ?? createdMs;
    return Playlist(
      id: map['id'] as String,
      name: map['name'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      songs: songs,
    );
  }
}

/// Result summary returned when adding one or more tracks into a playlist.
class PlaylistAddResult {
  const PlaylistAddResult({
    required this.addedCount,
    required this.duplicateCount,
  });

  final int addedCount;
  final int duplicateCount;

  String toFeedbackMessage(String playlistName) {
    if (addedCount > 0 && duplicateCount > 0) {
      return '"$playlistName" listesine $addedCount şarkı eklendi ($duplicateCount zaten listedeydi).';
    }
    if (addedCount == 1) {
      return '1 şarkı "$playlistName" listesine eklendi.';
    }
    if (addedCount > 1) {
      return '$addedCount şarkı "$playlistName" listesine eklendi.';
    }
    if (duplicateCount > 0) {
      return 'Seçilen şarkılar zaten "$playlistName" listesinde.';
    }
    return 'Eklenecek şarkı seçilmedi.';
  }
}
