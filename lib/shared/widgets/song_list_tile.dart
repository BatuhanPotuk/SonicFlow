import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../features/library/domain/song.dart';
import '../extensions/context_extensions.dart';
import '../extensions/duration_extensions.dart';
import 'album_artwork.dart';

enum _SongMenuAction {
  queue('Sıraya ekle', Icons.queue_music_rounded),
  favorite('Favorilere ekle', Icons.favorite_border_rounded),
  playlist('Çalma listesine ekle', Icons.playlist_add_rounded),
  info('Şarkı bilgisi', Icons.info_outline_rounded);

  const _SongMenuAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Clean music track row: crisp cover, clear title/artist hierarchy,
/// right-aligned tabular duration and a single overflow menu.
class SongListTile extends StatelessWidget {
  const SongListTile({
    super.key,
    required this.song,
    this.isCurrent = false,
    this.onTap,
  });

  final Song song;

  /// Highlights the row subtly when it is the song loaded in the mini player.
  final bool isCurrent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    const rowRadius = BorderRadius.all(
      Radius.circular(AppDimensions.albumCardRadius),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spacingXs,
        vertical: 1,
      ),
      child: Material(
        color: isCurrent ? AppColors.activeTrackRow : Colors.transparent,
        borderRadius: rowRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: rowRadius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppDimensions.trackRowMinHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.spacingXs,
                AppDimensions.spacingXs - 1,
                0,
                AppDimensions.spacingXs - 1,
              ),
              child: Row(
                children: [
                  AlbumArtwork(
                    colorIndex: song.artworkIndex,
                    assetPath: song.coverAsset,
                    size: AppDimensions.trackRowArtworkSize,
                    borderRadius: AppDimensions.borderRadiusSm,
                    borderColor: isCurrent
                        ? AppColors.primary.withValues(alpha: 0.65)
                        : AppColors.artworkBorder,
                  ),
                  const SizedBox(width: AppDimensions.spacingSm),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (isCurrent) ...[
                              const Icon(
                                Icons.graphic_eq_rounded,
                                size: AppDimensions.iconXs,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium?.copyWith(
                                  fontSize: 15,
                                  color: isCurrent
                                      ? AppColors.primaryLight
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppDimensions.spacingXs),
                  Text(
                    song.duration.toClock,
                    style: AppTextStyles.duration.copyWith(
                      color: isCurrent
                          ? AppColors.primaryLight
                          : AppColors.textMuted,
                    ),
                  ),
                  PopupMenuButton<_SongMenuAction>(
                    tooltip: 'Şarkı seçenekleri',
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      size: AppDimensions.iconSm,
                      color: AppColors.textSecondary,
                    ),
                    onSelected: (action) =>
                        context.showComingSoon(action.label),
                    itemBuilder: (context) => [
                      for (final action in _SongMenuAction.values)
                        PopupMenuItem(
                          value: action,
                          child: Row(
                            children: [
                              Icon(action.icon, size: AppDimensions.iconSm),
                              const SizedBox(width: AppDimensions.spacingSm),
                              Text(action.label),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
