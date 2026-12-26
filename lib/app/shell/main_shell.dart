import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/home/presentation/home_collection.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/library/data/library_repository_impl.dart';
import '../../features/library/domain/library_repository.dart';
import '../../features/library/domain/song.dart';
import '../../features/library/presentation/library_controller.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/player/domain/audio_playback_engine.dart';
import '../../features/player/presentation/player_controller.dart';
import '../../features/player/presentation/widgets/mini_player.dart';
import '../../features/playlists/presentation/playlists_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../shared/widgets/feature_placeholder.dart';
import '../../shared/widgets/sonicflow_logo.dart';
import '../router/app_routes.dart';
import 'navigation_destinations.dart';
import 'widgets/main_bottom_navigation.dart';
import 'widgets/music_drawer.dart';

/// App shell: drawer + tab bodies + pinned mini player + bottom navigation.
///
/// Owns one [LibraryController] (SQLite persistence) and one centralized
/// [PlayerController] (`just_audio`) so every screen stays synchronized.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.repository,
    this.playbackEngine,
  });

  /// Optional overrides for clean testability and dependency injection.
  final LibraryRepository? repository;
  final AudioPlaybackEngine? playbackEngine;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final LibraryRepository _repository;
  late final bool _ownsRepository;
  late final LibraryController _libraryController;
  late final PlayerController _playerController;

  AppTab _tab = AppTab.home;
  String? _lastShownPlayerError;

  @override
  void initState() {
    super.initState();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? LibraryRepositoryImpl();
    _libraryController = LibraryController(repository: _repository);
    _playerController = PlayerController(
      engine: widget.playbackEngine,
      fileExistsCheck: _repository.fileExists,
    );

    _libraryController.addListener(_onLibraryChanged);
    _playerController.addListener(_onPlayerChanged);
    _libraryController.loadLibrary();
  }

  @override
  void dispose() {
    _libraryController.removeListener(_onLibraryChanged);
    _playerController.removeListener(_onPlayerChanged);
    _playerController.dispose();
    _libraryController.dispose();
    if (_ownsRepository) {
      _repository.close();
    }
    super.dispose();
  }

  void _onLibraryChanged() {
    if (!_libraryController.isLoading) {
      _playerController.syncWithLibrary(_libraryController.songs);
    }
  }

  void _onPlayerChanged() {
    final error = _playerController.errorMessage;
    if (error != null && error != _lastShownPlayerError && mounted) {
      _lastShownPlayerError = error;
      _showSnackBar(error);
    } else if (error == null) {
      _lastShownPlayerError = null;
    }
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
      return;
    }

    await _playerController.playSong(song, queue: _libraryController.songs);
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

  void _openNowPlaying() {
    if (_playerController.currentSong == null) return;
    Navigator.of(context).pushNamed(
      AppRoutes.nowPlaying,
      arguments: _playerController,
    );
  }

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
      'Bu bölüm ilerleyen günlerde kütüphane filtreleri ve oynatma '
      'istatistikleriyle detaylandırılacak.',
    );
  }

  void _onSearch() {
    _openPlaceholder(
      'Ara',
      Icons.search_rounded,
      'Şarkı, albüm ve sanatçı araması ilerleyen günlerde eklenecek.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_libraryController, _playerController]),
      builder: (context, _) {
        final playerState = _playerController.state;
        final activeSong = playerState.currentSong;
        final canSkipPrev =
            playerState.hasPrevious || playerState.position > Duration.zero;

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
                  currentSongId: activeSong?.id,
                  isPlaying: playerState.isPlaying,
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
                  currentSongId: activeSong?.id,
                  isPlaying: playerState.isPlaying,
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
                if (activeSong != null) ...[
                  MiniPlayer(
                    song: activeSong,
                    position: playerState.position,
                    duration: playerState.effectiveDuration,
                    progress: playerState.progress,
                    isPlaying: playerState.isPlaying,
                    isLoading: playerState.isLoading,
                    canSkipPrevious: canSkipPrev,
                    canSkipNext: playerState.hasNext,
                    onTap: _openNowPlaying,
                    onPrevious: _playerController.skipToPrevious,
                    onPlayPause: _playerController.togglePlayPause,
                    onNext: _playerController.skipToNext,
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
