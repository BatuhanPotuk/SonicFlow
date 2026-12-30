import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/widgets/empty_library_view.dart';
import '../../../shared/widgets/menu_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/skeleton_loading.dart';
import '../../../shared/widgets/song_list_tile.dart';
import '../domain/song.dart';

/// Persistent music library tab listing all imported MP3 tracks.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({
    super.key,
    required this.songs,
    required this.isLoading,
    required this.isImporting,
    required this.onImportMp3,
    required this.onSongTap,
    required this.onDeleteSong,
    this.favoriteSongIds = const {},
    this.onToggleFavorite,
    this.onAddToPlaylist,
    this.currentSongId,
    this.isPlaying = false,
  });

  final List<Song> songs;
  final Set<String> favoriteSongIds;
  final bool isLoading;
  final bool isImporting;
  final String? currentSongId;
  final bool isPlaying;
  final VoidCallback onImportMp3;
  final ValueChanged<Song> onSongTap;
  final ValueChanged<Song>? onToggleFavorite;
  final ValueChanged<Song>? onAddToPlaylist;
  final ValueChanged<Song> onDeleteSong;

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
        SliverAppBar(
          pinned: true,
          leading: const MenuButton(),
          title: const Text('Kütüphane'),
          actions: [
            TextButton.icon(
              onPressed: isImporting ? null : onImportMp3,
              icon: isImporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryLight,
                      ),
                    )
                  : const Icon(Icons.add_rounded, size: AppDimensions.iconSm),
              label: const Text('MP3 Ekle'),
            ),
            const SizedBox(width: AppDimensions.spacingXs),
          ],
        ),
        if (isImporting)
          const SliverToBoxAdapter(child: LinearProgressIndicator()),
        if (isLoading && songs.isEmpty)
          SliverPadding(
            padding: contentPadding,
            sliver: const SliverToBoxAdapter(
              child: LibraryLoadingSkeleton(),
            ),
          )
        else if (songs.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyLibraryView(
              isImporting: isImporting,
              onImportMp3: onImportMp3,
            ),
          )
        else ...[
          SliverPadding(
            padding: contentPadding,
            sliver: SliverToBoxAdapter(
              child: SectionHeader(
                title: 'Tüm Şarkılar',
                subtitle: '${songs.length} şarkı',
                topSpacing: AppDimensions.spacingXs,
              ),
            ),
          ),
          SliverPadding(
            padding: contentPadding,
            sliver: SliverList.builder(
              itemCount: songs.length,
              itemBuilder: (context, index) {
                final song = songs[index];
                final isCurrent = song.id == currentSongId;
                return SongListTile(
                  key: ValueKey(song.id),
                  song: song,
                  isCurrent: isCurrent,
                  isPlaying: isCurrent && isPlaying,
                  isFavorite: favoriteSongIds.contains(song.id),
                  onTap: () => onSongTap(song),
                  onToggleFavorite: onToggleFavorite != null
                      ? () => onToggleFavorite!(song)
                      : null,
                  onAddToPlaylist: onAddToPlaylist != null
                      ? () => onAddToPlaylist!(song)
                      : null,
                  onDelete: () => onDeleteSong(song),
                );
              },
            ),
          ),
          const SliverToBoxAdapter(
            child: SizedBox(height: AppDimensions.spacingLg),
          ),
        ],
      ],
    );
  }
}
