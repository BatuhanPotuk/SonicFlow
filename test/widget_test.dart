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
      SonicFlowApp(libraryRepository: _InMemoryLibraryRepository()),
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

    await tester.pumpWidget(SonicFlowApp(libraryRepository: repo));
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

    await tester.pumpWidget(SonicFlowApp(libraryRepository: repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text(song.title).first);
    await tester.pump();

    expect(find.textContaining('Ses dosyası bulunamadı'), findsOneWidget);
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
        await tester.pumpWidget(SonicFlowApp(libraryRepository: repo));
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
      SonicFlowApp(libraryRepository: _InMemoryLibraryRepository()),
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

  testWidgets('mini player opens Now Playing; controls do not fake playback',
      (tester) async {
    _setSize(tester, const Size(360, 800));
    final song = SampleLibrary.previewSong;
    await tester.pumpWidget(
      SonicFlowApp(
        libraryRepository: _InMemoryLibraryRepository(initialSongs: [song]),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Oynat'));
    await tester.pump();
    expect(find.textContaining('henüz hazır değil'), findsOneWidget);
    expect(find.byTooltip('Duraklat'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.text(song.title),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(find.text('Şimdi Çalan'), findsOneWidget);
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
