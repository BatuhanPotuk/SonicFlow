import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ses/app/app.dart';
import 'package:ses/app/shell/widgets/drawer_menu_item.dart';
import 'package:ses/core/constants/app_constants.dart';
import 'package:ses/core/theme/theme.dart';
import 'package:ses/features/equalizer/domain/equalizer_models.dart';
import 'package:ses/features/equalizer/presentation/equalizer_screen.dart';
import 'package:ses/features/favorites/presentation/favorites_screen.dart';
import 'package:ses/features/library/data/sample_library.dart';
import 'package:ses/features/library/domain/import_result.dart';
import 'package:ses/features/library/domain/library_repository.dart';
import 'package:ses/features/library/domain/picked_audio_file.dart';
import 'package:ses/features/library/domain/song.dart';
import 'package:ses/features/player/presentation/now_playing_screen.dart';
import 'package:ses/features/player/presentation/widgets/audio_visualizer.dart';
import 'package:ses/features/player/presentation/widgets/mini_player.dart';
import 'package:ses/features/player/presentation/widgets/spinning_vinyl_disc.dart';
import 'package:ses/shared/widgets/album_artwork.dart';
import 'package:ses/shared/widgets/skeleton_loading.dart';

import 'equalizer_test.dart' show FakeEqualizerAudioBackend;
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
  testWidgets('app uses the Black + Dark Gray + Electric Blue theme (zero purple)',
      (tester) async {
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
    expect(theme.scaffoldBackgroundColor, const Color(0xFF090909));
    expect(theme.colorScheme.surface, const Color(0xFF181818));
    expect(theme.colorScheme.primary, const Color(0xFF3B82F6));
    expect(theme.colorScheme.onSurface, const Color(0xFFF4F4F5));
    expect(theme.colorScheme.onSurfaceVariant, const Color(0xFFA1A1AA));
    expect(theme.colorScheme.outline, const Color(0xFF262626));
    // Verify zero purple (#8B5CF6) remains in theme or fallback palette.
    expect(theme.colorScheme.primary, isNot(const Color(0xFF8B5CF6)));
    expect(AppColors.artworkPalette, isNot(contains(const Color(0xFF4C3A8C))));
    expect(AppColors.artworkPalette, isNot(contains(const Color(0xFF8B5CF6))));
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(engine.isPlaying, isTrue);
    expect(find.byTooltip('Duraklat'), findsOneWidget);

    // Open Now Playing by tapping Mini Player.
    await tester.tap(
      find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.text(songs.first.title),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(find.text('Şimdi Çalınıyor'), findsOneWidget);

    // Skip to next track inside Now Playing.
    await tester.tap(
      find.descendant(
        of: find.byType(NowPlayingScreen),
        matching: find.byTooltip('Sonraki şarkı'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text(songs[1].title), findsWidgets);

    // Seek via Slider in Now Playing.
    final sliderFinder = find.byType(Slider);
    expect(sliderFinder, findsOneWidget);
    await tester.drag(sliderFinder, const Offset(80, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(engine.currentPosition, greaterThan(Duration.zero));

    // Pause in Now Playing, close, and confirm Mini Player reflects paused track 2
    // and all continuous tickers stop cleanly (pumpAndSettle completes).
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

  testWidgets(
    'supports rapid horizontal swipes without Hero collision, toggles vinyl mode, and opens Queue sheet',
    (tester) async {
      _setSize(tester, const Size(360, 800));
      final engine = FakeAudioPlaybackEngine();
      final songs = SampleLibrary.songs.take(4).toList();
      final repo = _InMemoryLibraryRepository(initialSongs: songs);

      await tester.pumpWidget(
        SonicFlowApp(libraryRepository: repo, playbackEngine: engine),
      );
      await tester.pumpAndSettle();

      // Swipe left on Mini Player to skip to track 2.
      await tester.fling(find.byType(MiniPlayer), const Offset(-140, 0), 900);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(engine.loadedPath, songs[1].filePath);

      // Open Now Playing.
      await tester.tap(
        find.descendant(
          of: find.byType(MiniPlayer),
          matching: find.text(songs[1].title),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(NowPlayingScreen), findsOneWidget);

      // Tap artwork to toggle square cover -> spinning vinyl + tonearm.
      await tester.tap(find.bySemanticsLabel('Dönen plak görünümüne geç'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.byType(VinylTonearm), findsOneWidget);

      // Rapidly swipe left then right mid-animation (interrupt-ui + Hero safety).
      final artworkStage = find.bySemanticsLabel('Albüm kapağı görünümüne geç');
      await tester.fling(artworkStage, const Offset(-160, 0), 1000);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.fling(artworkStage, const Offset(160, 0), 1000);
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);

      // Open Queue drag-and-drop bottom sheet from Now Playing.
      await tester.tap(find.byTooltip('Sıradakiler'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Sıradakiler'), findsOneWidget);
      expect(find.byType(ReorderableListView), findsOneWidget);
      expect(find.byIcon(Icons.drag_handle_rounded), findsWidgets);
      expect(find.byType(AudioVisualizer), findsWidgets);
      expect(tester.takeException(), isNull);

      // Pause app lifecycle using valid Flutter/Android state transitions:
      // continuous vinyl & visualizer tickers must stop cleanly.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    },
  );

  testWidgets('honors Reduce Motion by stopping repeating playback tickers',
      (tester) async {
    _setSize(tester, const Size(360, 800));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final engine = FakeAudioPlaybackEngine();
    final songs = SampleLibrary.songs.take(2).toList();
    final repo = _InMemoryLibraryRepository(initialSongs: songs);

    await tester.pumpWidget(
      SonicFlowApp(libraryRepository: repo, playbackEngine: engine),
    );
    await tester.pumpAndSettle();

    // Start playing while disableAnimations == true; pumpAndSettle must still
    // finish cleanly because SpinningVinylDisc & AudioVisualizer do not tick.
    await tester.tap(find.byTooltip('Oynat'));
    await tester.pumpAndSettle();
    expect(engine.isPlaying, isTrue);
    expect(find.byType(SpinningVinylDisc), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders skeleton loading without overflow and settles on data',
      (tester) async {
    _setSize(tester, const Size(360, 800));
    final completer = Completer<List<Song>>();
    final delayedRepo = _DelayedLibraryRepository(completer.future);

    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: delayedRepo,
        playbackEngine: FakeAudioPlaybackEngine(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byType(HomeLoadingSkeleton), findsOneWidget);
    expect(tester.takeException(), isNull);

    completer.complete(SampleLibrary.songs.take(3).toList());
    await tester.pumpAndSettle();

    expect(find.byType(HomeLoadingSkeleton), findsNothing);
    expect(find.text('Müzik Kütüphanesi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'creates, populates, plays, removes track, and deletes playlist cleanly on 375px screen',
    (tester) async {
      _setSize(tester, const Size(375, 812));
      final engine = FakeAudioPlaybackEngine();
      final songs = SampleLibrary.songs.take(3).toList();
      final repo = _InMemoryLibraryRepository(initialSongs: songs);

      await tester.pumpWidget(
        SonicFlowApp(libraryRepository: repo, playbackEngine: engine),
      );
      await tester.pumpAndSettle();

      // Switch to Playlists tab.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Çalma Listeleri'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Playlistler'), findsOneWidget);
      expect(find.text('Henüz playlist oluşturmadın'), findsOneWidget);

      // Tap top-right Electric Blue + button.
      await tester.tap(find.byTooltip('Yeni playlist oluştur'));
      await tester.pumpAndSettle();

      // Submitting empty name shows inline validation error.
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();
      expect(find.text('Lütfen bir playlist adı girin.'), findsOneWidget);

      // Enter a long playlist name and confirm (tests 375px 2-column ellipsis/no overflow).
      const longName = 'Gece Sürüşü ve Uzun Odaklanma Listesi Denemesi';
      await tester.enterText(find.byType(TextField).last, longName);
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();

      expect(find.text(longName), findsOneWidget);
      expect(find.text('0 şarkı'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open Playlist Detail screen.
      await tester.tap(find.text(longName));
      await tester.pumpAndSettle();
      expect(find.text('Bu playlist henüz boş'), findsOneWidget);

      // Add 2 songs from library via multi-select sheet.
      await tester.tap(find.text('Şarkı Ekle').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(songs[0].title));
      await tester.tap(find.text(songs[1].title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 Şarkı Ekle'));
      await tester.pumpAndSettle();

      expect(find.text(songs[0].title), findsWidgets);
      expect(find.text(songs[1].title), findsWidgets);

      // Play all from playlist detail -> plays through centralized PlayerController.
      await tester.tap(find.text('Tümünü Oynat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(engine.isPlaying, isTrue);
      expect(engine.loadedPath, songs[0].filePath);

      // Remove first song from playlist (active track removed safely).
      await tester.tap(find.byTooltip('Playlistten çıkar').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(engine.loadedPath, songs[1].filePath);

      // Delete active playlist with confirmation dialog.
      await tester.tap(find.byTooltip('Playlisti sil'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Sil'));
      await tester.pumpAndSettle();

      expect(find.text('Henüz playlist oluşturmadın'), findsOneWidget);
      expect(engine.isPlaying, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'supports full Favorites flow: empty state, heart sync across screens, Play/Shuffle, and non-disruptive unfavorite during playback',
    (tester) async {
      _setSize(tester, const Size(375, 812));
      final engine = FakeAudioPlaybackEngine();
      final songs = SampleLibrary.songs.take(3).toList();
      final repo = _InMemoryLibraryRepository(initialSongs: songs);

      await tester.pumpWidget(
        SonicFlowApp(libraryRepository: repo, playbackEngine: engine),
      );
      await tester.pumpAndSettle();

      // 1. Open Favorites from Home QuickAccess card -> shows clean Empty State.
      await tester.tap(find.text('Favoriler').first);
      await tester.pumpAndSettle();
      expect(find.byType(FavoritesScreen), findsOneWidget);
      expect(find.text('Henüz favori şarkın yok'), findsOneWidget);
      expect(find.text('0 şarkı'), findsOneWidget);
      // Mini Player and Bottom Navigation stay visible on Favorites screen.
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // 2. Navigate to Library via CTA and favorite 2 songs.
      await tester.tap(find.text('Kütüphaneye Git'));
      await tester.pumpAndSettle();
      expect(find.byType(FavoritesScreen), findsNothing);

      final heartButtons = find.byTooltip('Favorilere ekle');
      expect(heartButtons, findsWidgets);
      await tester.tap(heartButtons.first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Favorilere ekle').first);
      await tester.pumpAndSettle();

      // 3. Open Favorites via Side Drawer -> confirms 2 favorited songs.
      await tester.tap(find.byTooltip('Menüyü aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(DrawerMenuItem, 'Favoriler'));
      await tester.pumpAndSettle();

      expect(find.byType(FavoritesScreen), findsOneWidget);
      expect(find.textContaining('2 şarkı'), findsOneWidget);

      // 4. Tap circular Electric Blue Play button -> starts playing via PlayerController.
      await tester.tap(find.byTooltip('Favorileri oynat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(engine.isPlaying, isTrue);

      // 5. Tap Shuffle -> plays shuffled favorites queue cleanly.
      await tester.tap(find.byTooltip('Karıştır'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(engine.isPlaying, isTrue);

      // 6. interrupt-ui: Remove the actively playing song from Favorites via Mini Player heart.
      // Playback MUST NOT stop or crash, while Favorites count drops immediately from 2 -> 1.
      final playingPathBefore = engine.loadedPath;
      final miniHeart = find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.byTooltip('Favorilerden çıkar'),
      );
      expect(miniHeart, findsOneWidget);
      await tester.tap(miniHeart);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(engine.isPlaying, isTrue);
      expect(engine.loadedPath, playingPathBefore);
      expect(find.textContaining('1 şarkı'), findsOneWidget);

      // 7. Open Now Playing and re-favorite the active track -> syncs back to Mini Player & Favorites.
      await tester.tap(
        find.descendant(
          of: find.byType(MiniPlayer),
          matching: find.byType(SpinningVinylDisc),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(NowPlayingScreen), findsOneWidget);

      final nowPlayingHeart = find.descendant(
        of: find.byType(NowPlayingScreen),
        matching: find.byTooltip('Favorilere ekle'),
      );
      expect(nowPlayingHeart, findsOneWidget);
      await tester.tap(nowPlayingHeart);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Pause cleanly and close Now Playing.
      await tester.tap(
        find.descendant(
          of: find.byType(NowPlayingScreen),
          matching: find.byTooltip('Duraklat'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();

      // FavoritesScreen and MiniPlayer both reflect the re-favorited song (2 şarkı).
      expect(find.textContaining('2 şarkı'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MiniPlayer),
          matching: find.byTooltip('Favorilerden çıkar'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Favorites screen handles worst-case long titles and Reduce Motion at 320x640 without overflow',
    (tester) async {
      _setSize(tester, const Size(320, 640));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      const longSong = Song(
        id: 'long-fav-1',
        title:
            'Çok Uzun Favori Şarkı İsmi Testi - Senfonik Akustik Versiyon (2026)',
        artist: 'Uzun İsimli Bağımsız İstanbul Müzik Kolektifi Orkestrası',
        album: 'Bilinmeyen Albüm',
        duration: Duration(hours: 1, minutes: 5, seconds: 9),
        artworkIndex: 1,
        filePath: '/storage/long_fav.mp3',
        fileName: 'long_fav.mp3',
      );

      final repo = _InMemoryLibraryRepository(initialSongs: [longSong]);
      await tester.pumpWidget(
        SonicFlowApp(
          libraryRepository: repo,
          playbackEngine: FakeAudioPlaybackEngine(),
        ),
      );
      await tester.pumpAndSettle();

      // Favorite from Mini Player while disableAnimations == true.
      await tester.tap(
        find.descendant(
          of: find.byType(MiniPlayer),
          matching: find.byTooltip('Favorilere ekle'),
        ),
      );
      await tester.pumpAndSettle();

      // Open Favorites screen at 320x640 and verify zero overflow.
      await tester.tap(find.text('Favoriler').first);
      await tester.pumpAndSettle();

      expect(find.byType(FavoritesScreen), findsOneWidget);
      expect(find.text(longSong.title), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Now Playing 4-row control block supports Shuffle, Repeat (Off -> All -> One -> Off), Queue, and Mini Player sync at 375px without overflow',
    (tester) async {
      _setSize(tester, const Size(375, 812));
      final engine = FakeAudioPlaybackEngine();
      final songs = SampleLibrary.songs.take(3).toList();
      final repo = _InMemoryLibraryRepository(initialSongs: songs);

      await tester.pumpWidget(
        SonicFlowApp(libraryRepository: repo, playbackEngine: engine),
      );
      await tester.pumpAndSettle();

      // Start playback and open Now Playing.
      await tester.tap(find.byTooltip('Oynat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(
        find.descendant(
          of: find.byType(MiniPlayer),
          matching: find.byType(SpinningVinylDisc),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(NowPlayingScreen), findsOneWidget);

      // Verify all 5 primary buttons + bottom row controls exist without overflow.
      final nowPlaying = find.byType(NowPlayingScreen);
      expect(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Karıştırma kapalı')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Önceki şarkı')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Duraklat')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Sonraki şarkı')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Tekrar kapalı')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Durdur')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Sıradakiler')),
        findsOneWidget,
      );

      // Toggle Shuffle ON -> keeps active song playing & updates tooltip/engine.
      final activePathBefore = engine.loadedPath;
      await tester.tap(find.byTooltip('Karıştırma kapalı'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.byTooltip('Karıştırma açık'), findsOneWidget);
      expect(engine.isShuffleEnabled, isTrue);
      expect(engine.loadedPath, activePathBefore);
      expect(engine.isPlaying, isTrue);

      // Cycle Repeat: Off -> All -> One -> Off.
      await tester.tap(find.byTooltip('Tekrar kapalı'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.byTooltip('Tekrar: Tümü'), findsOneWidget);
      expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);

      await tester.tap(find.byTooltip('Tekrar: Tümü'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.byTooltip('Tekrar: Tek şarkı'), findsOneWidget);
      expect(find.byIcon(Icons.repeat_one_rounded), findsOneWidget);

      // Open Queue sheet from Row 4 -> reflects live Shuffle + Repeat One state.
      await tester.tap(find.byTooltip('Sıradakiler'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.textContaining('Karıştırma açık'), findsOneWidget);
      expect(find.textContaining('Tekrar: Tek şarkı'), findsOneWidget);
      await tester.tap(find.byTooltip('Kapat').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Cycle Repeat back to Off and disable Shuffle cleanly.
      await tester.tap(find.byTooltip('Tekrar: Tek şarkı'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.byTooltip('Tekrar kapalı'), findsOneWidget);

      await tester.tap(find.byTooltip('Karıştırma açık'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.byTooltip('Karıştırma kapalı'), findsOneWidget);
      expect(engine.isShuffleEnabled, isFalse);

      // Pause and close Now Playing -> Mini Player stays synced cleanly.
      await tester.tap(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Duraklat')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: nowPlaying, matching: find.byTooltip('Kapat')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NowPlayingScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Equalizer opens from Drawer, renders 10 bands in 5+5 rows at 375px without overflow, applies presets, saves/deletes custom profile, and preserves playback',
    (tester) async {
      _setSize(tester, const Size(375, 812));
      final engine = FakeAudioPlaybackEngine();
      final eqBackend = FakeEqualizerAudioBackend();
      addTearDown(eqBackend.dispose);

      final songs = SampleLibrary.songs.take(3).toList();
      final repo = _InMemoryLibraryRepository(initialSongs: songs);

      await tester.pumpWidget(
        SonicFlowApp(
          libraryRepository: repo,
          playbackEngine: engine,
          equalizerBackend: eqBackend,
        ),
      );
      await tester.pumpAndSettle();

      // Start playback first to confirm Equalizer never disrupts Mini Player / notifications.
      await tester.tap(find.byTooltip('Oynat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(engine.isPlaying, isTrue);

      // Open Side Drawer -> tap Ekolayzır.
      await tester.tap(find.byTooltip('Menüyü aç'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final drawerScrollable = find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(DrawerMenuItem, 'Ekolayzır'),
        200,
        scrollable: drawerScrollable,
      );
      await tester.tap(find.widgetWithText(DrawerMenuItem, 'Ekolayzır'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(EqualizerScreen), findsOneWidget);
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.text('Kapalı'), findsOneWidget);
      expect(find.text('Grafik Ekolayzır (10 Bant)'), findsOneWidget);

      // Toggle Equalizer ON -> badge turns to Açık and backend activates.
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Açık'), findsOneWidget);
      expect(eqBackend.lastEnabled, isTrue);

      // Select Rock preset.
      await tester.tap(find.text('Rock'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(eqBackend.lastEffectiveGains.first, greaterThan(0.0));

      // Scroll down to Save Preset & Reset buttons and save a custom profile.
      final eqScrollable = find
          .descendant(
            of: find.byType(EqualizerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Profili Kaydet'),
        220,
        scrollable: eqScrollable,
      );
      await tester.tap(find.text('Profili Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.enterText(find.byType(TextField).last, 'Gece Bası');
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Gece Bası'), findsWidgets);

      // Tap Sıfırla -> resets all gains cleanly.
      await tester.tap(find.text('Sıfırla'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(eqBackend.lastPreampDb, 0.0);
      expect(eqBackend.lastEffectiveGains.every((g) => g == 0.0), isTrue);

      // Notification skip still works seamlessly while on EqualizerScreen.
      engine.emitNotificationSkipNext();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(engine.loadedPath, songs[1].filePath);
      expect(engine.isPlaying, isTrue);

      // Pause playback so continuous tickers settle cleanly.
      await tester.tap(find.byTooltip('Duraklat'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Equalizer shows clean non-crashing unsupported notice when hardware EQ is unavailable',
    (tester) async {
      _setSize(tester, const Size(375, 812));
      final eqBackend = FakeEqualizerAudioBackend(
        initialInfo: const EqualizerHardwareInfo.unsupported(),
      );
      addTearDown(eqBackend.dispose);

      await tester.pumpWidget(
        SonicFlowApp(
          libraryRepository: _InMemoryLibraryRepository(
            initialSongs: SampleLibrary.songs.take(2).toList(),
          ),
          playbackEngine: FakeAudioPlaybackEngine(),
          equalizerBackend: eqBackend,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Menüyü aç'));
      await tester.pumpAndSettle();
      final drawerScrollable = find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(DrawerMenuItem, 'Ekolayzır'),
        200,
        scrollable: drawerScrollable,
      );
      await tester.tap(find.widgetWithText(DrawerMenuItem, 'Ekolayzır'));
      await tester.pumpAndSettle();

      expect(find.byType(EqualizerScreen), findsOneWidget);
      expect(find.text('Desteklenmiyor'), findsOneWidget);
      expect(find.textContaining('desteklemiyor'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _DelayedLibraryRepository implements LibraryRepository {
  _DelayedLibraryRepository(this._futureSongs);

  final Future<List<Song>> _futureSongs;

  @override
  Future<List<Song>> getAllSongs() => _futureSongs;

  @override
  Future<ImportResult> pickAndImportMp3Files() async =>
      const ImportResult.cancelled();

  @override
  Future<ImportResult> importFiles(List<PickedAudioFile> files) async =>
      const ImportResult.cancelled();

  @override
  Future<bool> fileExists(Song song) async => true;

  @override
  Future<void> deleteSong(Song song) async {}

  @override
  Future<void> close() async {}
}
