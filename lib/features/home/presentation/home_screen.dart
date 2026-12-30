import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/empty_library_view.dart';
import '../../../shared/widgets/skeleton_loading.dart';
import '../../library/domain/song.dart';
import 'home_collection.dart';
import 'widgets/home_app_bar.dart';
import 'widgets/quick_access_section.dart';
import 'widgets/recently_played_section.dart';
import 'widgets/song_list_section.dart';

/// SonicFlow home: recently played rail, suggested collections and the real
/// persisted music library. Lives inside the app shell.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.songs,
    required this.recentlyPlayed,
    required this.favorites,
    required this.recentlyAdded,
    required this.mostPlayed,
    required this.isLoading,
    required this.isImporting,
    required this.onSongTap,
    required this.onImportMp3,
    required this.onSearchTap,
    required this.onSeeAllLibrary,
    required this.onOpenCollection,
    required this.onDeleteSong,
    required this.onRetry,
    this.favoriteSongIds = const {},
    this.onToggleFavorite,
    this.onAddToPlaylist,
    this.currentSongId,
    this.isPlaying = false,
    this.errorMessage,
  });

  final List<Song> songs;
  final List<Song> recentlyPlayed;
  final List<Song> favorites;
  final Set<String> favoriteSongIds;
  final List<Song> recentlyAdded;
  final List<Song> mostPlayed;
  final bool isLoading;
  final bool isImporting;
  final String? currentSongId;
  final bool isPlaying;
  final String? errorMessage;
  final ValueChanged<Song> onSongTap;
  final ValueChanged<Song>? onToggleFavorite;
  final VoidCallback onImportMp3;
  final VoidCallback onSearchTap;
  final VoidCallback onSeeAllLibrary;
  final ValueChanged<HomeCollection> onOpenCollection;
  final ValueChanged<Song>? onAddToPlaylist;
  final ValueChanged<Song> onDeleteSong;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalInset = math.max(
      0.0,
      (screenWidth - AppDimensions.homeMaxContentWidth) / 2,
    );
    final contentPadding = EdgeInsets.symmetric(horizontal: horizontalInset);

    return CustomScrollView(
      slivers: [
        HomeAppBar(
          onImportTap: onImportMp3,
          onSearchTap: onSearchTap,
          isImporting: isImporting,
        ),
        if (isImporting)
          const SliverToBoxAdapter(child: LinearProgressIndicator()),
        ..._buildBodySlivers(context, contentPadding),
      ],
    );
  }

  List<Widget> _buildBodySlivers(
    BuildContext context,
    EdgeInsets contentPadding,
  ) {
    if (isLoading && songs.isEmpty) {
      return [
        SliverPadding(
          padding: contentPadding,
          sliver: const SliverToBoxAdapter(
            child: HomeLoadingSkeleton(),
          ),
        ),
      ];
    }

    if (errorMessage != null && songs.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _LibraryErrorView(
            message: errorMessage!,
            onRetry: onRetry,
          ),
        ),
      ];
    }

    if (songs.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyLibraryView(
            isImporting: isImporting,
            onImportMp3: onImportMp3,
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: contentPadding,
        sliver: SliverToBoxAdapter(
          child: RecentlyPlayedSection(
            songs: recentlyPlayed,
            currentSongId: currentSongId,
            onSongTap: onSongTap,
            onSeeAll: () => onOpenCollection(HomeCollection.recentlyPlayed),
          ),
        ),
      ),
      SliverPadding(
        padding: contentPadding,
        sliver: SliverToBoxAdapter(
          child: QuickAccessSection(
            entries: [
              QuickAccessEntry(
                collection: HomeCollection.favorites,
                count: favorites.length,
                previewSongs: favorites,
              ),
              QuickAccessEntry(
                collection: HomeCollection.recentlyAdded,
                count: recentlyAdded.length,
              ),
              QuickAccessEntry(
                collection: HomeCollection.mostPlayed,
                count: mostPlayed.length,
              ),
            ],
            onTap: onOpenCollection,
          ),
        ),
      ),
      SliverPadding(
        padding: contentPadding,
        sliver: SongListSection(
          title: 'Müzik Kütüphanesi',
          songs: songs,
          favoriteSongIds: favoriteSongIds,
          currentSongId: currentSongId,
          isPlaying: isPlaying,
          onSongTap: onSongTap,
          onToggleFavorite: onToggleFavorite,
          onSeeAll: onSeeAllLibrary,
          onAddToPlaylist: onAddToPlaylist,
          onDeleteSong: onDeleteSong,
        ),
      ),
      const SliverToBoxAdapter(
        child: SizedBox(height: AppDimensions.spacingLg),
      ),
    ];
  }
}

class _LibraryErrorView extends StatelessWidget {
  const _LibraryErrorView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.spacingXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: AppDimensions.iconXl,
                color: AppColors.error,
              ),
              const SizedBox(height: AppDimensions.spacingMd),
              Text(
                message,
                style: context.textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.spacingLg),
              ElevatedButton(
                onPressed: onRetry,
                child: const Text('Tekrar Dene'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
