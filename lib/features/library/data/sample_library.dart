import '../domain/song.dart';

/// Local, fictional sample library used to design and verify the interface.
///
/// No audio files are bundled and nothing is downloaded. Real on-device MP3
/// scanning and import will replace this list in Day 3–4.
abstract final class SampleLibrary {
  static const List<Song> songs = [
    Song(
      id: 's01',
      title: 'Gece Yolculuğu',
      artist: 'Mavi Deniz',
      album: 'Şehir Işıkları',
      duration: Duration(minutes: 3, seconds: 42),
      artworkIndex: 0,
      coverAsset: 'assets/covers/cover_gece_yolculugu.jpg',
      isFavorite: true,
      playCount: 48,
      addedDaysAgo: 2,
    ),
    Song(
      id: 's02',
      title: 'Neon Rüyalar',
      artist: 'Atlas Echo',
      album: 'Synthwave Nights',
      duration: Duration(minutes: 4, seconds: 15),
      artworkIndex: 1,
      coverAsset: 'assets/covers/cover_neon_ruyalar.jpg',
      playCount: 32,
      addedDaysAgo: 10,
    ),
    Song(
      id: 's03',
      title: 'Sessiz Liman',
      artist: 'Derin Akustik',
      album: 'Kıyı',
      duration: Duration(minutes: 3, seconds: 8),
      artworkIndex: 2,
      coverAsset: 'assets/covers/cover_sessiz_liman.jpg',
      isFavorite: true,
      playCount: 27,
      addedDaysAgo: 5,
    ),
    Song(
      id: 's04',
      title: 'Midnight Drive',
      artist: 'Luna Park',
      album: 'Afterglow',
      duration: Duration(minutes: 3, seconds: 56),
      artworkIndex: 3,
      coverAsset: 'assets/covers/cover_midnight_drive.jpg',
      playCount: 19,
      addedDaysAgo: 1,
    ),
    Song(
      id: 's05',
      title: 'Rüzgârın Sesi',
      artist: 'Ege Trio',
      album: 'Anadolu Esintisi',
      duration: Duration(minutes: 5, seconds: 11),
      artworkIndex: 4,
      coverAsset: 'assets/covers/cover_ruzgarin_sesi.jpg',
      isFavorite: true,
      playCount: 41,
      addedDaysAgo: 30,
    ),
    Song(
      id: 's06',
      title: 'Kırmızı Balon',
      artist: 'Pera Kolektif',
      album: 'Galata',
      duration: Duration(minutes: 2, seconds: 58),
      artworkIndex: 5,
      coverAsset: 'assets/covers/cover_kirmizi_balon.jpg',
      playCount: 12,
      addedDaysAgo: 3,
    ),
    Song(
      id: 's07',
      title: 'Sisli Şehir',
      artist: 'Nova Waves',
      album: 'Fog City',
      duration: Duration(minutes: 4, seconds: 44),
      artworkIndex: 6,
      coverAsset: 'assets/covers/cover_sisli_sehir.jpg',
      playCount: 8,
      addedDaysAgo: 14,
    ),
    Song(
      id: 's08',
      title: 'Yağmur Sonrası',
      artist: 'Selin Ay',
      album: 'Pastel',
      duration: Duration(minutes: 3, seconds: 27),
      artworkIndex: 7,
      coverAsset: 'assets/covers/cover_yagmur_sonrasi.jpg',
      isFavorite: true,
      playCount: 22,
      addedDaysAgo: 6,
    ),
    Song(
      id: 's09',
      title: 'Lo-Fi Sabahlar',
      artist: 'Kahve & Kayıt',
      album: 'Morning Tapes',
      duration: Duration(minutes: 2, seconds: 36),
      artworkIndex: 1,
      coverAsset: 'assets/covers/cover_lofi_sabahlar.jpg',
      playCount: 15,
      addedDaysAgo: 20,
    ),
    Song(
      id: 's10',
      title: 'Kuzey Işığı',
      artist: 'Aurora Band',
      album: 'Polar',
      duration: Duration(minutes: 4, seconds: 2),
      artworkIndex: 3,
      coverAsset: 'assets/covers/cover_kuzey_isigi.jpg',
      isFavorite: true,
      playCount: 36,
      addedDaysAgo: 45,
    ),
  ];

  /// Song shown in the mini player preview.
  static Song get previewSong => songs.first;

  static List<Song> get recentlyPlayed => songs.sublist(0, 6);

  static List<Song> get librarySongs => songs;

  static List<Song> get favorites =>
      songs.where((song) => song.isFavorite).toList();

  static List<Song> get recentlyAdded =>
      songs.where((song) => song.addedDaysAgo <= 7).toList();

  static List<Song> get mostPlayed =>
      songs.where((song) => song.playCount >= 30).toList();
}
