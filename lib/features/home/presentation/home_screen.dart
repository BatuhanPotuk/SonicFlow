import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../library/data/sample_library.dart';
import '../../library/domain/song.dart';
import 'home_collection.dart';
import 'widgets/home_app_bar.dart';
import 'widgets/quick_access_section.dart';
import 'widgets/recently_played_section.dart';
import 'widgets/song_list_section.dart';

/// SonicFlow home: recently played rail, suggested collections and a
/// prominent music library list. Lives inside the app shell.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onSongTap,
    required this.onSearchTap,
    required this.onSeeAllLibrary,
    required this.onOpenCollection,
    this.currentSongId,
  });

  final String? currentSongId;
  final ValueChanged<Song> onSongTap;
  final VoidCallback onSearchTap;
  final VoidCallback onSeeAllLibrary;
  final ValueChanged<HomeCollection> onOpenCollection;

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
        HomeAppBar(onSearchTap: onSearchTap),
        SliverPadding(
          padding: contentPadding,
          sliver: SliverToBoxAdapter(
            child: RecentlyPlayedSection(
              songs: SampleLibrary.recentlyPlayed,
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
                  count: SampleLibrary.favorites.length,
                  previewSongs: SampleLibrary.favorites,
                ),
                QuickAccessEntry(
                  collection: HomeCollection.recentlyAdded,
                  count: SampleLibrary.recentlyAdded.length,
                ),
                QuickAccessEntry(
                  collection: HomeCollection.mostPlayed,
                  count: SampleLibrary.mostPlayed.length,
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
            songs: SampleLibrary.librarySongs,
            currentSongId: currentSongId,
            onSongTap: onSongTap,
            onSeeAll: onSeeAllLibrary,
          ),
        ),
        const SliverToBoxAdapter(
          child: SizedBox(height: AppDimensions.spacingLg),
        ),
      ],
    );
  }
}
