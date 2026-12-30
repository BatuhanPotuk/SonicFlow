import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../features/library/domain/song.dart';
import '../../features/player/presentation/widgets/audio_visualizer.dart';
import '../extensions/context_extensions.dart';
import '../extensions/duration_extensions.dart';
import 'album_artwork.dart';
import 'favorite_heart_button.dart';

enum _SongMenuAction {
  queue('Sıraya ekle', Icons.queue_music_rounded),
  favorite('Favorilere ekle', Icons.favorite_border_rounded),
  playlist('Çalma listesine ekle', Icons.playlist_add_rounded),
  info('Şarkı bilgisi', Icons.info_outline_rounded),
  remove('Kütüphaneden kaldır', Icons.delete_outline_rounded);

  const _SongMenuAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Clean music track row: crisp cover, clear title/artist hierarchy,
/// right-aligned tabular duration, favorite heart toggle, and overflow menu.
class SongListTile extends StatelessWidget {
  const SongListTile({
    super.key,
    required this.song,
    this.isCurrent = false,
    this.isPlaying = false,
    this.isFavorite = false,
    this.onTap,
    this.onToggleFavorite,
    this.onAddToPlaylist,
    this.onDelete,
  });

  final Song song;

  /// Highlights the row subtly when it is the song loaded in the mini player.
  final bool isCurrent;

  /// Drives the compact 3-bar mini visualizer on the currently playing row.
  final bool isPlaying;

  /// Whether this track is currently in the user's Favorites.
  final bool isFavorite;
  final VoidCallback? onTap;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onAddToPlaylist;
  final VoidCallback? onDelete;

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
                    filePath: song.coverPath,
                    assetPath: song.coverAsset,
                    size: AppDimensions.trackRowArtworkSize,
                    borderRadius: AppDimensions.borderRadiusSm,
                    borderColor: song.isMissingFile
                        ? AppColors.error.withValues(alpha: 0.65)
                        : isCurrent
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
                            if (song.isMissingFile) ...[
                              const Icon(
                                Icons.error_outline_rounded,
                                size: AppDimensions.iconXs,
                                color: AppColors.error,
                              ),
                              const SizedBox(width: 6),
                            ] else if (isCurrent) ...[
                              AudioVisualizer.mini(isPlaying: isPlaying),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium?.copyWith(
                                  fontSize: 15,
                                  color: song.isMissingFile
                                      ? AppColors.textMuted
                                      : isCurrent
                                          ? AppColors.primaryLight
                                          : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          song.isMissingFile
                              ? 'Dosya bulunamadı · ${song.artist}'
                              : song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            color: song.isMissingFile
                                ? AppColors.error
                                : AppColors.textSecondary,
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
                  if (onToggleFavorite != null)
                    FavoriteHeartButton(
                      isFavorite: isFavorite,
                      compact: true,
                      onPressed: onToggleFavorite,
                    ),
                  PopupMenuButton<_SongMenuAction>(
                    tooltip: 'Şarkı seçenekleri',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: AppDimensions.minTouchTarget,
                    ),
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      size: AppDimensions.iconSm,
                      color: AppColors.textSecondary,
                    ),
                    onSelected: (action) {
                      if (action == _SongMenuAction.favorite &&
                          onToggleFavorite != null) {
                        onToggleFavorite!();
                        return;
                      }
                      if (action == _SongMenuAction.playlist &&
                          onAddToPlaylist != null) {
                        onAddToPlaylist!();
                        return;
                      }
                      if (action == _SongMenuAction.remove &&
                          onDelete != null) {
                        onDelete!();
                        return;
                      }
                      context.showComingSoon(action.label);
                    },
                    itemBuilder: (context) => [
                      for (final action in _SongMenuAction.values)
                        if (action != _SongMenuAction.remove ||
                            onDelete != null)
                          PopupMenuItem(
                            value: action,
                            child: Row(
                              children: [
                                Icon(
                                  action == _SongMenuAction.favorite &&
                                          isFavorite
                                      ? Icons.favorite_rounded
                                      : action.icon,
                                  size: AppDimensions.iconSm,
                                  color: action == _SongMenuAction.remove
                                      ? AppColors.error
                                      : action == _SongMenuAction.favorite &&
                                              isFavorite
                                          ? AppColors.primary
                                          : null,
                                ),
                                const SizedBox(width: AppDimensions.spacingSm),
                                Text(
                                  action == _SongMenuAction.favorite &&
                                          isFavorite
                                      ? 'Favorilerden çıkar'
                                      : action.label,
                                  style: action == _SongMenuAction.remove
                                      ? const TextStyle(color: AppColors.error)
                                      : null,
                                ),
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
