import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ses/app/app.dart';
import 'package:ses/app/shell/widgets/drawer_menu_item.dart';
import 'package:ses/core/constants/app_constants.dart';
import 'package:ses/core/theme/theme.dart';
import 'package:ses/features/library/data/sample_library.dart';
import 'package:ses/features/library/domain/import_result.dart';
import 'package:ses/features/library/domain/library_repository.dart';
import 'package:ses/features/library/domain/picked_audio_file.dart';
import 'package:ses/features/library/domain/song.dart';
import 'package:ses/features/player/presentation/now_playing_screen.dart';
import 'package:ses/features/player/presentation/widgets/mini_player.dart';
import 'package:ses/shared/widgets/album_artwork.dart';

import 'player_controller_test.dart' show FakeAudioPlaybackEngine;

/// Common Android phone & wider tablet/web sizes (logical pixels).
const _phoneSizes = <Size>[
  Size(320, 640), // small phone
  Size(360, 800), // typical phone
  Size(412, 915), // large phone
  Size(840, 900), // tablet / wide viewport
];

void _setSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

class _InMemoryLibraryRepository implements LibraryRepository {
  _InMemoryLibraryRepository({
    List<Song> initialSongs = const [],
    this.nextImportResult = const ImportResult.cancelled(),
    this.missingSongIds = const {},
  }) : _songs = List<Song>.from(initialSongs);

  final List<Song> _songs;
  ImportResult nextImportResult;
  Set<String> missingSongIds;

  @override
  Future<List<Song>> getAllSongs() async => _songs
      .map(
        (song) => song.copyWith(isMissingFile: missingSongIds.contains(song.id)),
      )
      .toList();

  @override
  Future<ImportResult> pickAndImportMp3Files() async {
    if (!nextImportResult.cancelled && nextImportResult.addedSongs.isNotEmpty) {
      _songs.insertAll(0, nextImportResult.addedSongs);
    }
    return nextImportResult;
  }

  @override
  Future<ImportResult> importFiles(List<PickedAudioFile> files) async =>
      nextImportResult;

  @override
  Future<bool> fileExists(Song song) async => !missingSongIds.contains(song.id);

  @override
  Future<void> deleteSong(Song song) async {
    _songs.removeWhere((item) => item.id == song.id);
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('app uses the dark-first design system theme', (tester) async {
    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: _InMemoryLibraryRepository(),
        playbackEngine: FakeAudioPlaybackEngine(),
      ),
    );
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final theme = app.theme!;
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.colorScheme.surface, AppColors.surface);
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.colorScheme.secondary, AppColors.secondary);
  });

  testWidgets('shows empty library state and updates immediately after MP3 import',
      (tester) async {
    _setSize(tester, const Size(360, 800));
    final importedSong = SampleLibrary.songs.first;
    final repo = _InMemoryLibraryRepository(
      nextImportResult: ImportResult(addedSongs: [importedSong]),
    );

    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: repo,
        playbackEngine: FakeAudioPlaybackEngine(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Müzik kütüphanen henüz boş'), findsOneWidget);
    expect(find.text('MP3 Dosyası Seç'), findsOneWidget);
    expect(find.byType(MiniPlayer), findsNothing);

    await tester.tap(find.text('MP3 Dosyası Seç'));
    await tester.pumpAndSettle();

    expect(find.text('1 şarkı kütüphaneye eklendi.'), findsOneWidget);
    expect(find.text('Müzik Kütüphanesi'), findsOneWidget);
    expect(find.byType(MiniPlayer), findsOneWidget);
  });

  testWidgets('shows clear error when tapping a song whose file is missing',
      (tester) async {
    _setSize(tester, const Size(360, 800));
    final song = SampleLibrary.songs.first;
    final repo = _InMemoryLibraryRepository(
      initialSongs: [song],
      missingSongIds: {song.id},
    );

    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: repo,
        playbackEngine: FakeAudioPlaybackEngine(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(song.title).first);
    await tester.pump();

    expect(find.textContaining('Ses dosyası bulunamadı'), findsOneWidget);
  });

  testWidgets('syncs playback across Library, Mini Player, and Now Playing',
      (tester) async {
    _setSize(tester, const Size(360, 800));
    final engine = FakeAudioPlaybackEngine();
    final songs = SampleLibrary.songs.take(3).toList();
    final repo = _InMemoryLibraryRepository(initialSongs: songs);

    await tester.pumpWidget(
      SonicFlowApp(libraryRepository: repo, playbackEngine: engine),
    );
    await tester.pumpAndSettle();

    // Start playback from Mini Player play button.
    await tester.tap(find.byTooltip('Oynat'));
    await tester.pumpAndSettle();
    expect(engine.isPlaying, isTrue);
    expect(find.byTooltip('Duraklat'), findsOneWidget);

    // Open Now Playing by tapping Mini Player.
    await tester.tap(
      find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.text(songs.first.title),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(find.text('Şimdi Çalınıyor'), findsOneWidget);

    // Skip to next track inside Now Playing.
    await tester.tap(
      find.descendant(
        of: find.byType(NowPlayingScreen),
        matching: find.byTooltip('Sonraki şarkı'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(songs[1].title), findsWidgets);

    // Seek via Slider in Now Playing.
    final sliderFinder = find.byType(Slider);
    expect(sliderFinder, findsOneWidget);
    await tester.drag(sliderFinder, const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(engine.currentPosition, greaterThan(Duration.zero));

    // Pause in Now Playing, close, and confirm Mini Player reflects paused track 2.
    await tester.tap(
      find.descendant(
        of: find.byType(NowPlayingScreen),
        matching: find.byTooltip('Duraklat'),
      ),
    );
    await tester.pumpAndSettle();
    expect(engine.isPlaying, isFalse);

    await tester.tap(find.byTooltip('Kapat'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingScreen), findsNothing);
    expect(
      find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.text(songs[1].title),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.byTooltip('Oynat'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'handles worst-case long names, missing artwork, and long durations at 320x640',
    (tester) async {
      _setSize(tester, const Size(320, 640));
      final engine = FakeAudioPlaybackEngine()
        ..nextLoadedDuration = const Duration(hours: 1, minutes: 12, seconds: 45);

      const extremeSong = Song(
        id: 'extreme',
        title:
            'Çok Uzun Bir Senfonik Elektronik Parça Başlığı Denemesi (Live Remastered 2026)',
        artist: 'İstanbul Gece Kolektifi & Kuzey Senfoni Orkestrası Ensemble',
        album: 'Bilinmeyen Albüm',
        duration: Duration(hours: 1, minutes: 12, seconds: 45),
        artworkIndex: 2,
        filePath: '/storage/extreme.mp3',
        fileName: 'extreme.mp3',
      );

      final repo = _InMemoryLibraryRepository(initialSongs: [extremeSong]);
      await tester.pumpWidget(
        SonicFlowApp(libraryRepository: repo, playbackEngine: engine),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(MiniPlayer), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(MiniPlayer),
          matching: find.text(extremeSong.title),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NowPlayingScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NowPlayingScreen),
          matching: find.text('1:12:45'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(NowPlayingScreen),
          matching: find.text('0:00'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('supports swipe-up on Mini Player and swipe-down dismiss on Now Playing',
      (tester) async {
    _setSize(tester, const Size(360, 800));
    final song = SampleLibrary.songs.first;
    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: _InMemoryLibraryRepository(initialSongs: [song]),
        playbackEngine: FakeAudioPlaybackEngine(),
      ),
    );
    await tester.pumpAndSettle();

    // Fling Mini Player upward to open Now Playing.
    await tester.fling(find.byType(MiniPlayer), const Offset(0, -140), 900);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingScreen), findsOneWidget);

    // Drag Now Playing downward past dismiss threshold to close.
    await tester.fling(find.byType(NowPlayingScreen), const Offset(0, 260), 900);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingScreen), findsNothing);
  });

  for (final size in _phoneSizes) {
    testWidgets(
      'populated home renders without overflow at ${size.width.toInt()}x'
      '${size.height.toInt()}',
      (tester) async {
        _setSize(tester, size);
        final repo = _InMemoryLibraryRepository(
          initialSongs: SampleLibrary.songs,
        );
        await tester.pumpWidget(
          SonicFlowApp(
            libraryRepository: repo,
            playbackEngine: FakeAudioPlaybackEngine(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppConstants.appName), findsOneWidget);
        expect(find.text('Son Çalınanlar'), findsOneWidget);
        expect(find.text('Önerilenler'), findsOneWidget);
        expect(find.byType(MiniPlayer), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Müzik Kütüphanesi'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Müzik Kütüphanesi'), findsOneWidget);
        expect(find.byType(MiniPlayer), findsOneWidget);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -240));
        await tester.pumpAndSettle();
        expect(find.byType(MiniPlayer), findsOneWidget);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 120));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Menüyü aç'));
        await tester.pumpAndSettle();
        expect(find.text(AppConstants.appTagline), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('drawer shows categories and switches tabs', (tester) async {
    _setSize(tester, const Size(360, 800));
    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: _InMemoryLibraryRepository(
          initialSongs: SampleLibrary.songs,
        ),
        playbackEngine: FakeAudioPlaybackEngine(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Menüyü aç'));
    await tester.pumpAndSettle();

    expect(find.text('MÜZİK'), findsOneWidget);
    expect(find.text('SES ARAÇLARI'), findsOneWidget);

    final drawerScrollable = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('UYGULAMA'),
      200,
      scrollable: drawerScrollable,
    );
    expect(find.text('UYGULAMA'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(DrawerMenuItem, 'Ana Sayfa'),
      -200,
      scrollable: drawerScrollable,
    );
    final homeItem = tester.widget<DrawerMenuItem>(
      find.widgetWithText(DrawerMenuItem, 'Ana Sayfa'),
    );
    expect(homeItem.selected, isTrue);

    await tester.tap(find.widgetWithText(DrawerMenuItem, 'Tüm Şarkılar'));
    await tester.pumpAndSettle();

    expect(find.text(AppConstants.appTagline), findsNothing);
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.selectedIndex, 1);
    expect(find.text('MP3 Ekle'), findsOneWidget);
  });

  testWidgets('bottom navigation switches tabs', (tester) async {
    _setSize(tester, const Size(360, 800));
    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: _InMemoryLibraryRepository(),
        playbackEngine: FakeAudioPlaybackEngine(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Ayarlar'),
      ),
    );
    await tester.pumpAndSettle();

    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.selectedIndex, 3);
    expect(
      find.text('Uygulama ayarları ilerleyen günlerde eklenecek.'),
      findsOneWidget,
    );
  });

  testWidgets('AlbumArtwork renders understated fallback when cover is missing',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: Center(
            child: AlbumArtwork(colorIndex: 0, size: 80),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.album_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
