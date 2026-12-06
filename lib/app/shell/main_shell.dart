import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/home/presentation/home_collection.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/library/data/sample_library.dart';
import '../../features/library/domain/song.dart';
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
/// The mini player and bottom nav live in `bottomNavigationBar`, so the body
/// is laid out above them and scrolling content never slides underneath.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  AppTab _tab = AppTab.home;

  /// Song loaded into the mini player (sample data, not playing).
  Song _currentSong = SampleLibrary.previewSong;

  /// Static preview value until real playback exists (Day 5–6).
  static const double _previewProgress = 0.32;

  void _selectTab(AppTab tab) {
    if (tab != _tab) setState(() => _tab = tab);
  }

  void _selectSong(Song song) {
    if (song.id != _currentSong.id) setState(() => _currentSong = song);
  }

  void _openPlaceholder(String title, IconData icon, String message) {
    Navigator.of(context).pushNamed(
      AppRoutes.placeholder,
      arguments: PlaceholderPageArgs(title: title, icon: icon, message: message),
    );
  }

  void _openNowPlaying() {
    Navigator.of(context).pushNamed(
      AppRoutes.nowPlaying,
      arguments: _currentSong,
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
      'Bu liste müzik kütüphanesi ve oynatma altyapısı hazır olduğunda '
      'gerçek şarkılarınla dolacak.',
    );
  }

  void _onSearch() {
    _openPlaceholder(
      'Ara',
      Icons.search_rounded,
      'Şarkı, albüm ve sanatçı araması müzik kütüphanesiyle birlikte gelecek.',
    );
  }

  @override
  Widget build(BuildContext context) {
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
              currentSongId: _currentSong.id,
              onSongTap: _selectSong,
              onSearchTap: _onSearch,
              onSeeAllLibrary: () => _selectTab(AppTab.library),
              onOpenCollection: _onOpenCollection,
            ),
            const LibraryScreen(),
            const PlaylistsScreen(),
            const SettingsScreen(),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiniPlayer(
              song: _currentSong,
              progress: _previewProgress,
              onTap: _openNowPlaying,
              onPrevious: _onPlaybackControl,
              onPlayPause: _onPlaybackControl,
              onNext: _onPlaybackControl,
            ),
            const Divider(),
            MainBottomNavigation(
              currentTab: _tab,
              onTabSelected: _selectTab,
            ),
          ],
        ),
      ),
    );
  }
}
