import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../library/domain/song.dart';
import 'recently_played_item.dart';

/// Horizontally scrolling rail of recently played album covers.
class RecentlyPlayedSection extends StatelessWidget {
  const RecentlyPlayedSection({
    super.key,
    required this.songs,
    required this.onSongTap,
    required this.onSeeAll,
    this.currentSongId,
  });

  final List<Song> songs;
  final String? currentSongId;
  final ValueChanged<Song> onSongTap;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) return const SizedBox.shrink();

    // Rail height tracks the user's text scale so captions never clip.
    final scaler = MediaQuery.textScalerOf(context);
    final railHeight = AppDimensions.recentlyPlayedItemWidth +
        7 +
        scaler.scale(19) +
        1 +
        scaler.scale(17) +
        AppDimensions.spacingXxs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Son Çalınanlar',
          actionLabel: 'Tümü',
          onAction: onSeeAll,
          topSpacing: AppDimensions.spacingXs,
        ),
        SizedBox(
          height: railHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.spacingMd,
            ),
            itemCount: songs.length,
            separatorBuilder: (context, index) =>
                const SizedBox(width: AppDimensions.spacingSm),
            itemBuilder: (context, index) {
              final song = songs[index];
              return RecentlyPlayedItem(
                key: ValueKey(song.id),
                song: song,
                isCurrent: song.id == currentSongId,
                onTap: () => onSongTap(song),
              );
            },
          ),
        ),
      ],
    );
  }
}
