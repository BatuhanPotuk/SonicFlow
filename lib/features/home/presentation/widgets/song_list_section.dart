import 'package:flutter/material.dart';

import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/song_list_tile.dart';
import '../../../library/domain/song.dart';

/// "Müzik Kütüphanesi" sliver section: section header + lazy [SliverList.builder].
class SongListSection extends StatelessWidget {
  const SongListSection({
    super.key,
    required this.title,
    required this.songs,
    required this.onSongTap,
    this.favoriteSongIds = const {},
    this.onToggleFavorite,
    this.onSeeAll,
    this.onAddToPlaylist,
    this.onDeleteSong,
    this.currentSongId,
    this.isPlaying = false,
  });

  final String title;
  final List<Song> songs;
  final Set<String> favoriteSongIds;
  final String? currentSongId;
  final bool isPlaying;
  final ValueChanged<Song> onSongTap;
  final ValueChanged<Song>? onToggleFavorite;
  final VoidCallback? onSeeAll;
  final ValueChanged<Song>? onAddToPlaylist;
  final ValueChanged<Song>? onDeleteSong;

  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: SectionHeader(
            title: title,
            subtitle: '${songs.length} şarkı',
            actionLabel: onSeeAll != null ? 'Tümü' : null,
            onAction: onSeeAll,
          ),
        ),
        SliverList.builder(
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
              onDelete: onDeleteSong != null ? () => onDeleteSong!(song) : null,
            );
          },
        ),
      ],
    );
  }
}
