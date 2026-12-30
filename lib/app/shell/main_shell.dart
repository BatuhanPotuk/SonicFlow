import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/favorites/data/favorites_repository_impl.dart';
import '../../features/favorites/domain/favorites_repository.dart';
import '../../features/favorites/presentation/favorites_controller.dart';
import '../../features/favorites/presentation/favorites_screen.dart';
import '../../features/home/presentation/home_collection.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/library/data/library_repository_impl.dart';
import '../../features/library/domain/library_repository.dart';
import '../../features/library/domain/song.dart';
import '../../features/library/presentation/library_controller.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/player/domain/audio_playback_engine.dart';
import '../../features/player/presentation/now_playing_screen.dart';
import '../../features/player/presentation/player_controller.dart';
import '../../features/player/presentation/widgets/mini_player.dart';
import '../../features/playlists/data/playlist_repository_impl.dart';
import '../../features/playlists/domain/playlist.dart';
import '../../features/playlists/domain/playlist_repository.dart';
import '../../features/playlists/presentation/playlist_detail_screen.dart';
import '../../features/playlists/presentation/playlists_controller.dart';
import '../../features/playlists/presentation/playlists_screen.dart';
import '../../features/playlists/presentation/widgets/create_playlist_dialog.dart';
import '../../features/playlists/presentation/widgets/playlist_picker_sheet.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../shared/widgets/feature_placeholder.dart';
import '../../shared/widgets/sonicflow_logo.dart';
import '../router/app_routes.dart';
import 'navigation_destinations.dart';
import 'widgets/main_bottom_navigation.dart';
import 'widgets/music_drawer.dart';

/// App shell: drawer + tab bodies + Favorites view + pinned mini player + bottom navigation.
///
/// Owns one [LibraryController] (SQLite persistence), one [PlaylistsController],
/// one [FavoritesController] all sharing the single SQLite database, and one
/// centralized [PlayerController] (`just_audio` + `audio_service`) so every
/// screen stays synchronized.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.repository,
    this.playlistRepository,
    this.favoritesRepository,
    this.playbackEngine,
  });

  /// Optional overrides for clean testability and dependency injection.
  final LibraryRepository? repository;
  final PlaylistRepository? playlistRepository;
  final FavoritesRepository? favoritesRepository;
  final AudioPlaybackEngine? playbackEngine;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final LibraryRepository _repository;
  late final bool _ownsRepository;
  late final PlaylistRepository _playlistRepository;
  late final FavoritesRepository _favoritesRepository;
  late final LibraryController _libraryController;
  late final PlaylistsController _playlistsController;
  late final FavoritesController _favoritesController;
  late final PlayerController _playerController;

  AppTab _tab = AppTab.home;
  bool _showingFavorites = false;
  String? _lastShownPlayerError;

  @override
  void initState() {
    super.initState();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? LibraryRepositoryImpl();
    _playlistRepository = widget.playlistRepository ??
        (_repository is LibraryRepositoryImpl
            ? PlaylistRepositoryImpl(database: _repository.database)
            : _InMemoryFallbackPlaylistRepository(
                librarySongsProvider: () => _libraryController.songs,
              ));
    _favoritesRepository = widget.favoritesRepository ??
        (_repository is LibraryRepositoryImpl
            ? FavoritesRepositoryImpl(database: _repository.database)
            : _InMemoryFallbackFavoritesRepository(
                librarySongsProvider: () => _libraryController.songs,
              ));

    _libraryController = LibraryController(repository: _repository);
    _playlistsController = PlaylistsController(repository: _playlistRepository);
    _favoritesController = FavoritesController(repository: _favoritesRepository);
    _playerController = PlayerController(
      engine: widget.playbackEngine,
      fileExistsCheck: _repository.fileExists,
    );

    _libraryController.addListener(_onLibraryChanged);
    _playerController.addListener(_onPlayerChanged);
    _libraryController.loadLibrary();
    _playlistsController.loadPlaylists();
    _favoritesController.loadFavorites();
  }

  @override
  void dispose() {
    _libraryController.removeListener(_onLibraryChanged);
    _playerController.removeListener(_onPlayerChanged);
    _playerController.dispose();
    _favoritesController.dispose();
    _playlistsController.dispose();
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
    if (tab != _tab || _showingFavorites) {
      setState(() {
        _tab = tab;
        _showingFavorites = false;
      });
    }
  }

  void _openFavorites() {
    if (!_showingFavorites) {
      setState(() => _showingFavorites = true);
    }
  }

  void _closeFavorites() {
    if (_showingFavorites) {
      setState(() => _showingFavorites = false);
    }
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

    if (!result.cancelled && result.addedCount > 0) {
      await _playlistsController.loadPlaylists(silent: true);
      await _favoritesController.loadFavorites(silent: true);
    }

    final feedback = result.toFeedbackMessage();
    if (feedback != null && mounted) {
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

    await _playlistsController.loadPlaylists(silent: true);
    await _favoritesController.loadFavorites(silent: true);
    if (!mounted) return;
    _showSnackBar('"${song.title}" kütüphaneden kaldırıldı.');
  }

  // ---------------------------------------------------------------------------
  // Favorites Actions
  // ---------------------------------------------------------------------------

  /// Toggles favorite status across all screens without mutating or interrupting
  /// the active playback queue (`interrupt-ui` guarantee).
  Future<void> _onToggleFavorite(Song song) async {
    await _favoritesController.toggleFavorite(song);
    if (!mounted) return;

    final error = _favoritesController.errorMessage;
    if (error != null) {
      _showSnackBar(error);
      _favoritesController.clearError();
    }
  }

  Future<void> _onPlayFavorites({
    Song? startSong,
    bool shuffle = false,
  }) async {
    final favorites = _favoritesController.favoriteSongs;
    if (favorites.isEmpty) {
      _showSnackBar('Favoriler boş. Oynatmak için şarkı ekleyin.');
      return;
    }

    if (shuffle) {
      final playable =
          favorites.where((s) => !s.isMissingFile).toList(growable: false);
      final source = playable.isNotEmpty ? playable : favorites;
      final shuffled = List<Song>.of(source)..shuffle(math.Random());
      final target = shuffled.first;
      final exists = await _repository.fileExists(target);
      if (!mounted) return;
      if (!exists) {
        _showSnackBar(
          'Ses dosyası bulunamadı. Dosya silinmiş veya taşınmış olabilir.',
        );
        return;
      }
      await _playerController.playSong(target, queue: shuffled);
      return;
    }

    final target = startSong ??
        favorites.where((s) => !s.isMissingFile).firstOrNull ??
        favorites.first;
    final exists = await _repository.fileExists(target);
    if (!mounted) return;
    if (!exists) {
      _showSnackBar(
        'Ses dosyası bulunamadı. Dosya silinmiş veya taşınmış olabilir.',
      );
      return;
    }

    await _playerController.playSong(target, queue: favorites);
  }

  // ---------------------------------------------------------------------------
  // Playlist Actions
  // ---------------------------------------------------------------------------

  Future<Playlist?> _onCreatePlaylist() async {
    final name = await CreatePlaylistDialog.show(context);
    if (name == null || !mounted) return null;

    final created = await _playlistsController.createPlaylist(name);
    if (!mounted) return null;

    final error = _playlistsController.errorMessage;
    if (error != null) {
      _showSnackBar(error);
      _playlistsController.clearError();
      return null;
    }

    if (created != null) {
      _showSnackBar('"${created.name}" oluşturuldu.');
    }
    return created;
  }

  Future<void> _onAddSongToPlaylist(Song song) async {
    final choice = await PlaylistPickerSheet.show(
      context,
      song: song,
      playlists: _playlistsController.playlists,
    );
    if (choice == null || !mounted) return;

    Playlist? target;
    switch (choice) {
      case ExistingPlaylistChoice(:final playlist):
        target = playlist;
      case CreateNewPlaylistChoice():
        target = await _onCreatePlaylist();
    }
    if (target == null || !mounted) return;

    final result = await _playlistsController.addSongs(target.id, [song]);
    if (!mounted) return;

    final error = _playlistsController.errorMessage;
    if (error != null) {
      _showSnackBar(error);
      _playlistsController.clearError();
      return;
    }

    // Keep active playlist queue synchronized if the user added to it while playing.
    final refreshed = _playlistsController.playlistById(target.id);
    if (refreshed != null &&
        _playerController.activePlaylistId == target.id) {
      await _playerController.onPlaylistTracksUpdated(
        target.id,
        refreshed.songs,
        fallbackLibrary: _libraryController.songs,
      );
    }

    if (result != null && mounted) {
      _showSnackBar(result.toFeedbackMessage(target.name));
    }
  }

  Future<void> _onPlayPlaylist(
    Playlist playlist, {
    Song? startSong,
  }) async {
    final latest = _playlistsController.playlistById(playlist.id) ?? playlist;
    if (latest.isEmpty) {
      _showSnackBar('"${latest.name}" boş. Oynatmak için şarkı ekleyin.');
      return;
    }

    // Toggle pause/resume if tapping Play on the currently active playlist card.
    if (startSong == null &&
        _playerController.activePlaylistId == latest.id &&
        _playerController.currentSong != null) {
      await _playerController.togglePlayPause();
      return;
    }

    final target = startSong ??
        latest.songs.where((s) => !s.isMissingFile).firstOrNull ??
        latest.songs.first;

    final exists = await _repository.fileExists(target);
    if (!mounted) return;
    if (!exists) {
      _showSnackBar(
        'Ses dosyası bulunamadı. Dosya silinmiş veya taşınmış olabilir.',
      );
      return;
    }

    await _playerController.playSong(
      target,
      queue: latest.songs,
      playlistId: latest.id,
    );
  }

  Future<bool> _onDeletePlaylist(Playlist playlist) async {
    final deleted = await _playlistsController.deletePlaylist(playlist.id);
    if (!mounted) return false;

    final error = _playlistsController.errorMessage;
    if (error != null) {
      _showSnackBar(error);
      _playlistsController.clearError();
      return false;
    }

    if (deleted) {
      await _playerController.onPlaylistDeleted(
        playlist.id,
        fallbackLibrary: _libraryController.songs,
      );
      if (mounted) {
        _showSnackBar('"${playlist.name}" silindi.');
      }
    }
    return deleted;
  }

  Future<void> _onRemoveSongFromPlaylist(Playlist playlist, Song song) async {
    final removed = await _playlistsController.removeSong(playlist.id, song.id);
    if (!mounted) return;

    final error = _playlistsController.errorMessage;
    if (error != null) {
      _showSnackBar(error);
      _playlistsController.clearError();
      return;
    }

    if (removed) {
      final refreshed = _playlistsController.playlistById(playlist.id);
      await _playerController.onPlaylistTracksUpdated(
        playlist.id,
        refreshed?.songs ?? const [],
        fallbackLibrary: _libraryController.songs,
      );
      if (mounted) {
        _showSnackBar('"${song.title}" listeden çıkarıldı.');
      }
    }
  }

  void _openPlaylistDetail(Playlist playlist) {
    Navigator.of(context).pushNamed(
      AppRoutes.playlistDetail,
      arguments: PlaylistDetailArgs(
        playlistId: playlist.id,
        playlistsController: _playlistsController,
        libraryController: _libraryController,
        playerController: _playerController,
        favoritesController: _favoritesController,
        onPlayPlaylist: _onPlayPlaylist,
        onDeletePlaylist: _onDeletePlaylist,
        onRemoveSongFromPlaylist: _onRemoveSongFromPlaylist,
        onToggleFavorite: _onToggleFavorite,
      ),
    );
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
      arguments: NowPlayingArgs(
        controller: _playerController,
        favoritesController: _favoritesController,
        onToggleFavorite: _onToggleFavorite,
      ),
    );
  }

  void _onDrawerSelected(DrawerDestination destination) {
    if (destination == DrawerDestination.favorites) {
      _openFavorites();
      return;
    }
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
    if (collection == HomeCollection.favorites) {
      _openFavorites();
      return;
    }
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
      listenable: Listenable.merge([
        _libraryController,
        _playlistsController,
        _favoritesController,
        _playerController,
      ]),
      builder: (context, _) {
        final playerState = _playerController.state;
        final activeSong = playerState.currentSong;
        final canSkipPrev =
            playerState.hasPrevious || playerState.position > Duration.zero;
        final favoriteSongs = _favoritesController.favoriteSongs;
        final favoriteIds = _favoritesController.favoriteIds;

        return PopScope(
          canPop: !_showingFavorites && _tab == AppTab.home,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            if (_showingFavorites) {
              _closeFavorites();
            } else {
              _selectTab(AppTab.home);
            }
          },
          child: Scaffold(
            drawer: MusicDrawer(
              selected: _showingFavorites
                  ? DrawerDestination.favorites
                  : DrawerDestination.forTab(_tab),
              onSelected: _onDrawerSelected,
            ),
            body: _showingFavorites
                ? FavoritesScreen(
                    songs: favoriteSongs,
                    isLoading: _favoritesController.isLoading,
                    currentSongId: activeSong?.id,
                    isPlaying: playerState.isPlaying,
                    onBack: _closeFavorites,
                    onPlayAll: () => _onPlayFavorites(),
                    onShufflePlay: () => _onPlayFavorites(shuffle: true),
                    onSongTap: (song) => _onPlayFavorites(startSong: song),
                    onToggleFavorite: _onToggleFavorite,
                    onBrowseLibrary: () => _selectTab(AppTab.library),
                    onAddToPlaylist: _onAddSongToPlaylist,
                    onDeleteSong: _onDeleteSong,
                  )
                : IndexedStack(
                    index: _tab.index,
                    children: [
                      HomeScreen(
                        songs: _libraryController.songs,
                        recentlyPlayed: _libraryController.recentlyPlayed,
                        favorites: favoriteSongs,
                        favoriteSongIds: favoriteIds,
                        recentlyAdded: _libraryController.recentlyAdded,
                        mostPlayed: _libraryController.mostPlayed,
                        isLoading: _libraryController.isLoading,
                        isImporting: _libraryController.isImporting,
                        currentSongId: activeSong?.id,
                        isPlaying: playerState.isPlaying,
                        errorMessage: _libraryController.errorMessage,
                        onSongTap: _onSongTap,
                        onToggleFavorite: _onToggleFavorite,
                        onImportMp3: _onImportMp3,
                        onSearchTap: _onSearch,
                        onSeeAllLibrary: () => _selectTab(AppTab.library),
                        onOpenCollection: _onOpenCollection,
                        onAddToPlaylist: _onAddSongToPlaylist,
                        onDeleteSong: _onDeleteSong,
                        onRetry: _libraryController.loadLibrary,
                      ),
                      LibraryScreen(
                        songs: _libraryController.songs,
                        favoriteSongIds: favoriteIds,
                        isLoading: _libraryController.isLoading,
                        isImporting: _libraryController.isImporting,
                        currentSongId: activeSong?.id,
                        isPlaying: playerState.isPlaying,
                        onImportMp3: _onImportMp3,
                        onSongTap: _onSongTap,
                        onToggleFavorite: _onToggleFavorite,
                        onAddToPlaylist: _onAddSongToPlaylist,
                        onDeleteSong: _onDeleteSong,
                      ),
                      PlaylistsScreen(
                        playlists: _playlistsController.filteredPlaylists,
                        searchQuery: _playlistsController.searchQuery,
                        isLoading: _playlistsController.isLoading,
                        activePlaylistId: playerState.activePlaylistId,
                        isPlaying: playerState.isPlaying,
                        onSearchChanged: _playlistsController.setSearchQuery,
                        onCreatePlaylist: _onCreatePlaylist,
                        onOpenPlaylist: _openPlaylistDetail,
                        onPlayPlaylist: _onPlayPlaylist,
                      ),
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
                    isFavorite: _favoritesController.isFavorite(activeSong.id),
                    onTap: _openNowPlaying,
                    onPrevious: _playerController.skipToPrevious,
                    onPlayPause: _playerController.togglePlayPause,
                    onNext: _playerController.skipToNext,
                    onToggleFavorite: () => _onToggleFavorite(activeSong),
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

/// Lightweight in-memory fallback used only when a test injects a custom fake
/// [LibraryRepository] without also supplying a [PlaylistRepository].
class _InMemoryFallbackPlaylistRepository implements PlaylistRepository {
  _InMemoryFallbackPlaylistRepository({
    required this.librarySongsProvider,
  });

  final List<Song> Function() librarySongsProvider;
  final List<Playlist> _items = <Playlist>[];
  int _seq = 0;

  @override
  Future<List<Playlist>> getAllPlaylists() async => List.unmodifiable(_items);

  @override
  Future<Playlist> createPlaylist(String name) async {
    final now = DateTime.now();
    final created = Playlist(
      id: 'mem_pl_${++_seq}',
      name: name.trim(),
      createdAt: now,
      updatedAt: now,
    );
    _items.insert(0, created);
    return created;
  }

  @override
  Future<void> deletePlaylist(String playlistId) async {
    _items.removeWhere((p) => p.id == playlistId);
  }

  @override
  Future<PlaylistAddResult> addSongsToPlaylist({
    required String playlistId,
    required List<String> songIds,
  }) async {
    final index = _items.indexWhere((p) => p.id == playlistId);
    if (index == -1) {
      return const PlaylistAddResult(addedCount: 0, duplicateCount: 0);
    }

    final playlist = _items[index];
    final byId = {for (final s in librarySongsProvider()) s.id: s};
    final existingIds = playlist.songs.map((s) => s.id).toSet();
    final updatedSongs = List<Song>.of(playlist.songs);
    var added = 0;
    var dupes = 0;

    for (final id in songIds) {
      if (existingIds.contains(id)) {
        dupes++;
        continue;
      }
      final song = byId[id];
      if (song != null) {
        existingIds.add(id);
        updatedSongs.add(song);
        added++;
      }
    }

    _items[index] = playlist.copyWith(
      songs: List.unmodifiable(updatedSongs),
      updatedAt: DateTime.now(),
    );
    return PlaylistAddResult(addedCount: added, duplicateCount: dupes);
  }

  @override
  Future<void> removeSongFromPlaylist({
    required String playlistId,
    required String songId,
  }) async {
    final index = _items.indexWhere((p) => p.id == playlistId);
    if (index == -1) return;
    final playlist = _items[index];
    _items[index] = playlist.copyWith(
      songs: List.unmodifiable(
        playlist.songs.where((s) => s.id != songId),
      ),
      updatedAt: DateTime.now(),
    );
  }
}

/// Lightweight in-memory fallback used only when a test injects a custom fake
/// [LibraryRepository] without also supplying a [FavoritesRepository].
class _InMemoryFallbackFavoritesRepository implements FavoritesRepository {
  _InMemoryFallbackFavoritesRepository({
    required this.librarySongsProvider,
  });

  final List<Song> Function() librarySongsProvider;
  final List<String> _orderedIds = <String>[];

  @override
  Future<List<Song>> getFavoriteSongs() async {
    final byId = {for (final s in librarySongsProvider()) s.id: s};
    _orderedIds.removeWhere((id) => !byId.containsKey(id));
    return List.unmodifiable(
      _orderedIds.map((id) => byId[id]!.copyWith(isFavorite: true)),
    );
  }

  @override
  Future<bool> addFavorite(String songId) async {
    if (_orderedIds.contains(songId)) return false;
    _orderedIds.insert(0, songId);
    return true;
  }

  @override
  Future<bool> removeFavorite(String songId) async {
    final before = _orderedIds.length;
    _orderedIds.remove(songId);
    return _orderedIds.length < before;
  }

  @override
  Future<bool> toggleFavorite(String songId) async {
    if (_orderedIds.contains(songId)) {
      _orderedIds.remove(songId);
      return false;
    }
    _orderedIds.insert(0, songId);
    return true;
  }
}
