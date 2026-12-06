import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../../shared/widgets/pressable_scale.dart';
import '../../../library/domain/song.dart';

/// Editorial album-forward card used in the horizontal "Son Çalınanlar" rail.
class RecentlyPlayedItem extends StatelessWidget {
  const RecentlyPlayedItem({
    super.key,
    required this.song,
    required this.onTap,
    this.isCurrent = false,
    this.width = AppDimensions.recentlyPlayedItemWidth,
  });

  final Song song;
  final VoidCallback onTap;
  final bool isCurrent;
  final double width;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    const coverRadius = BorderRadius.all(
      Radius.circular(AppDimensions.albumCardRadius),
    );

    return SizedBox(
      width: width,
      child: PressableScale(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: coverRadius,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AlbumArtwork(
                  colorIndex: song.artworkIndex,
                  filePath: song.coverPath,
                  assetPath: song.coverAsset,
                  size: width,
                  borderRadius: coverRadius,
                  borderColor: isCurrent
                      ? AppColors.primary
                      : AppColors.artworkBorder,
                  borderWidth: isCurrent
                      ? AppDimensions.borderWidthFocused
                      : AppDimensions.borderWidth,
                ),
                const SizedBox(height: 7),
                Text(
                  song.title,
                  style: textTheme.titleSmall?.copyWith(
                    color: isCurrent
                        ? AppColors.primaryLight
                        : AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  song.artist,
                  style: textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
