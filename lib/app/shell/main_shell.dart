import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/home/presentation/home_collection.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/library/data/library_repository_impl.dart';
import '../../features/library/domain/library_repository.dart';
import '../../features/library/domain/song.dart';
import '../../features/library/presentation/library_controller.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/player/presentation/widgets/mini_player.dart';
import '../../features/playlists/presentation/playlists_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../shared/extensions/context_extensions.dart';
import '../../shared/widgets/feature_placeholder.dart';
import '../../shared/widgets/sonicflow_logo.dart';
import '../router/app_routes.dart';
import 'navigation_destinations.dart';
import 'widgets/main_bottom_navigation.dart';
import 'widgets/music_drawer.dart';

/// App shell: drawer + tab bodies + pinned mini player + bottom navigation.
///
/// Owns [LibraryController] so Home, Library, and MiniPlayer share one
/// persistent source of truth backed by SQLite.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.repository});

  /// Optional repository override for tests and custom dependency wiring.
  final LibraryRepository? repository;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final LibraryRepository _repository;
  late final bool _ownsRepository;
  late final LibraryController _libraryController;

  AppTab _tab = AppTab.home;

  /// Static visual preview value until real audio playback arrives (Day 5–6).
  static const double _previewProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? LibraryRepositoryImpl();
    _libraryController = LibraryController(repository: _repository);
    _libraryController.loadLibrary();
  }

  @override
  void dispose() {
    _libraryController.dispose();
    if (_ownsRepository) {
      _repository.close();
    }
    super.dispose();
  }

  void _selectTab(AppTab tab) {
    if (tab != _tab) setState(() => _tab = tab);
  }

  Future<void> _onSongTap(Song song) async {
    final status = await _libraryController.selectSong(song);
    if (!mounted) return;
    if (status == SongSelectionStatus.missingFile) {
      _showSnackBar(
        'Ses dosyası bulunamadı. Dosya silinmiş veya taşınmış olabilir.',
      );
    }
  }

  Future<void> _onImportMp3() async {
    final result = await _libraryController.importMp3Files();
    if (!mounted) return;

    final error = _libraryController.errorMessage;
    if (error != null) {
      _showSnackBar(error);
      _libraryController.clearError();
      return;
    }

    final feedback = result.toFeedbackMessage();
    if (feedback != null) {
      _showSnackBar(feedback);
    }
  }

  Future<void> _onDeleteSong(Song song) async {
    await _libraryController.deleteSong(song);
    if (!mounted) return;

    final error = _libraryController.errorMessage;
    if (error != null) {
      _showSnackBar(error);
      _libraryController.clearError();
      return;
    }
    _showSnackBar('"${song.title}" kütüphaneden kaldırıldı.');
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  void _openPlaceholder(String title, IconData icon, String message) {
    Navigator.of(context).pushNamed(
      AppRoutes.placeholder,
      arguments: PlaceholderPageArgs(title: title, icon: icon, message: message),
    );
  }

  void _openNowPlaying(Song song) {
    Navigator.of(context).pushNamed(
      AppRoutes.nowPlaying,
      arguments: song,
    );
  }

  void _onPlaybackControl() => context.showComingSoon('Müzik oynatma');

  void _onDrawerSelected(DrawerDestination destination) {
    final tab = destination.tab;
    if (tab != null) {
      _selectTab(tab);
      return;
    }
    if (destination == DrawerDestination.about) {
      showAboutDialog(
        context: context,
        applicationName: AppConstants.appName,
        applicationVersion: AppConstants.appVersion,
        applicationIcon: const SonicFlowLogo(),
        applicationLegalese: AppConstants.appTagline,
      );
      return;
    }
    _openPlaceholder(destination.label, destination.icon, destination.message);
  }

  void _onOpenCollection(HomeCollection collection) {
    _openPlaceholder(
      collection.label,
      collection.icon,
      'Bu bölüm 4. gün kütüphane görünümü ve oynatma istatistikleriyle '
      'detaylandırılacak.',
    );
  }

  void _onSearch() {
    _openPlaceholder(
      'Ara',
      Icons.search_rounded,
      'Şarkı, albüm ve sanatçı araması 4. gün kütüphane geliştirmesinde '
      'eklenecek.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _libraryController,
      builder: (context, _) {
        final selectedSong = _libraryController.selectedSong;

        return PopScope(
          canPop: _tab == AppTab.home,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _selectTab(AppTab.home);
          },
          child: Scaffold(
            drawer: MusicDrawer(
              selected: DrawerDestination.forTab(_tab),
              onSelected: _onDrawerSelected,
            ),
            body: IndexedStack(
              index: _tab.index,
              children: [
                HomeScreen(
                  songs: _libraryController.songs,
                  recentlyPlayed: _libraryController.recentlyPlayed,
                  favorites: _libraryController.favorites,
                  recentlyAdded: _libraryController.recentlyAdded,
                  mostPlayed: _libraryController.mostPlayed,
                  isLoading: _libraryController.isLoading,
                  isImporting: _libraryController.isImporting,
                  currentSongId: selectedSong?.id,
                  errorMessage: _libraryController.errorMessage,
                  onSongTap: _onSongTap,
                  onImportMp3: _onImportMp3,
                  onSearchTap: _onSearch,
                  onSeeAllLibrary: () => _selectTab(AppTab.library),
                  onOpenCollection: _onOpenCollection,
                  onDeleteSong: _onDeleteSong,
                  onRetry: _libraryController.loadLibrary,
                ),
                LibraryScreen(
                  songs: _libraryController.songs,
                  isLoading: _libraryController.isLoading,
                  isImporting: _libraryController.isImporting,
                  currentSongId: selectedSong?.id,
                  onImportMp3: _onImportMp3,
                  onSongTap: _onSongTap,
                  onDeleteSong: _onDeleteSong,
                ),
                const PlaylistsScreen(),
                const SettingsScreen(),
              ],
            ),
            bottomNavigationBar: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selectedSong != null) ...[
                  MiniPlayer(
                    song: selectedSong,
                    progress: _previewProgress,
                    onTap: () => _openNowPlaying(selectedSong),
                    onPrevious: _onPlaybackControl,
                    onPlayPause: _onPlaybackControl,
                    onNext: _onPlaybackControl,
                  ),
                  const Divider(),
                ],
                MainBottomNavigation(
                  currentTab: _tab,
                  onTabSelected: _selectTab,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
