import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../library/domain/song.dart';

/// Square 1:1 cover preview for playlists:
/// - 4+ tracks -> crisp 2x2 collage
/// - 1..3 tracks -> lead track cover
/// - 0 tracks -> understated dark SonicFlow disc placeholder
class PlaylistCoverCollage extends StatelessWidget {
  const PlaylistCoverCollage({
    super.key,
    required this.coverSongs,
    this.size,
    this.borderRadius = AppDimensions.borderRadiusMd,
  });

  final List<Song> coverSongs;
  final double? size;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (coverSongs.length >= 4) {
      content = _TwoByTwoCollage(songs: coverSongs.take(4).toList());
    } else if (coverSongs.isNotEmpty) {
      final lead = coverSongs.first;
      content = AlbumArtwork(
        colorIndex: lead.artworkIndex,
        filePath: lead.coverPath,
        assetPath: lead.coverAsset,
        borderRadius: BorderRadius.zero,
        borderColor: Colors.transparent,
        borderWidth: 0,
      );
    } else {
      content = const _EmptyPlaylistArtwork();
    }

    final framed = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: AppColors.artworkBorder,
          width: AppDimensions.borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: content,
      ),
    );

    return ExcludeSemantics(
      child: size != null
          ? SizedBox.square(dimension: size, child: framed)
          : AspectRatio(aspectRatio: 1, child: framed),
    );
  }
}

class _TwoByTwoCollage extends StatelessWidget {
  const _TwoByTwoCollage({required this.songs});

  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _tile(songs[0])),
                const SizedBox(width: 1),
                Expanded(child: _tile(songs[1])),
              ],
            ),
          ),
          const SizedBox(height: 1),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _tile(songs[2])),
                const SizedBox(width: 1),
                Expanded(child: _tile(songs[3])),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(Song song) {
    return AlbumArtwork(
      colorIndex: song.artworkIndex,
      filePath: song.coverPath,
      assetPath: song.coverAsset,
      borderRadius: BorderRadius.zero,
      borderColor: Colors.transparent,
      borderWidth: 0,
    );
  }
}

class _EmptyPlaylistArtwork extends StatelessWidget {
  const _EmptyPlaylistArtwork();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.drawerSurface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.biggest.shortestSide;
          final badgeSize = (side * 0.44).clamp(36.0, 84.0);
          return Center(
            child: Container(
              width: badgeSize,
              height: badgeSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primaryContainer,
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.35),
                  width: 1.0,
                ),
              ),
              child: Icon(
                Icons.queue_music_rounded,
                size: badgeSize * 0.5,
                color: AppColors.primaryLight,
              ),
            ),
          );
        },
      ),
    );
  }
}
