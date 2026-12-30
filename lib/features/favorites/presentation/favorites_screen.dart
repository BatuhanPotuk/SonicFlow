import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/extensions/duration_extensions.dart';
import '../../../shared/widgets/album_artwork.dart';
import '../../../shared/widgets/favorite_heart_button.dart';
import '../../../shared/widgets/pressable_scale.dart';
import '../../../shared/widgets/skeleton_loading.dart';
import '../../library/domain/song.dart';
import '../../player/presentation/widgets/audio_visualizer.dart';

enum _FavoriteTrackAction {
  playlist('Çalma listesine ekle', Icons.playlist_add_rounded),
  removeFavorite('Favorilerden çıkar', Icons.favorite_border_rounded),
  deleteFromLibrary('Kütüphaneden kaldır', Icons.delete_outline_rounded);

  const _FavoriteTrackAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Spotify *Liked Songs*-inspired Favorites screen built strictly with
/// SonicFlow's Black (`#090909`), Dark Gray (`#181818`), and Electric Blue
/// (`#3B82F6`) design tokens.
///
/// Supports:
/// - Soft low-saturation dark electric-blue hero gradient melting into `#090909`.
/// - Bold title, tabular song count, electric-blue heart cover badge, Shuffle,
///   and circular Electric Blue Play button.
/// - Compact track rows with real album covers, instant heart toggle, and 3-dot
///   action menu.
/// - Clean empty state and narrow-screen (320px / 375px) overflow safety.
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({
    super.key,
    required this.songs,
    required this.isLoading,
    required this.onBack,
    required this.onPlayAll,
    required this.onShufflePlay,
    required this.onSongTap,
    required this.onToggleFavorite,
    required this.onBrowseLibrary,
    this.onAddToPlaylist,
    this.onDeleteSong,
    this.currentSongId,
    this.isPlaying = false,
  });

  final List<Song> songs;
  final bool isLoading;
  final String? currentSongId;
  final bool isPlaying;
  final VoidCallback onBack;
  final VoidCallback onPlayAll;
  final VoidCallback onShufflePlay;
  final ValueChanged<Song> onSongTap;
  final ValueChanged<Song> onToggleFavorite;
  final VoidCallback onBrowseLibrary;
  final ValueChanged<Song>? onAddToPlaylist;
  final ValueChanged<Song>? onDeleteSong;

  Duration get _totalDuration =>
      songs.fold(Duration.zero, (sum, song) => sum + song.duration);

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
        SliverToBoxAdapter(
          child: _FavoritesHeroHeader(
            songCount: songs.length,
            totalDuration: _totalDuration,
            horizontalInset: horizontalInset,
            onBack: onBack,
            onPlayAll: songs.isEmpty ? null : onPlayAll,
            onShufflePlay: songs.isEmpty ? null : onShufflePlay,
          ),
        ),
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
            child: _EmptyFavoritesView(onBrowseLibrary: onBrowseLibrary),
          )
        else ...[
          SliverPadding(
            padding: contentPadding,
            sliver: SliverList.builder(
              itemCount: songs.length,
              itemBuilder: (context, index) {
                final song = songs[index];
                final isCurrent = song.id == currentSongId;
                return _FavoriteTrackRow(
                  key: ValueKey('fav-track-${song.id}'),
                  song: song,
                  isCurrent: isCurrent,
                  isPlaying: isCurrent && isPlaying,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSongTap(song);
                  },
                  onToggleFavorite: () => onToggleFavorite(song),
                  onAddToPlaylist: onAddToPlaylist != null
                      ? () => onAddToPlaylist!(song)
                      : null,
                  onDelete: onDeleteSong != null
                      ? () => onDeleteSong!(song)
                      : null,
                );
              },
            ),
          ),
          const SliverToBoxAdapter(
            child: SizedBox(height: AppDimensions.spacingXl),
          ),
        ],
      ],
    );
  }
}

class _FavoritesHeroHeader extends StatelessWidget {
  const _FavoritesHeroHeader({
    required this.songCount,
    required this.totalDuration,
    required this.horizontalInset,
    required this.onBack,
    required this.onPlayAll,
    required this.onShufflePlay,
  });

  final int songCount;
  final Duration totalDuration;
  final double horizontalInset;
  final VoidCallback onBack;
  final VoidCallback? onPlayAll;
  final VoidCallback? onShufflePlay;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final hasSongs = songCount > 0;
    final countSummary = totalDuration > Duration.zero
        ? '$songCount şarkı · ${totalDuration.toElapsedClock}'
        : '$songCount şarkı';

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.primary.withValues(alpha: 0.26),
            AppColors.primaryContainer.withValues(alpha: 0.42),
            AppColors.background,
          ],
          stops: const [0.0, 0.56, 1.0],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalInset + AppDimensions.spacingXs,
            AppDimensions.spacingXxs,
            horizontalInset + AppDimensions.spacingMd,
            AppDimensions.spacingMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top navigation bar with 48x48dp back button.
              Row(
                children: [
                  IconButton(
                    onPressed: onBack,
                    tooltip: 'Geri',
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.spacingXs),
              // Hero badge + bold "Favoriler" title + tabular song counter.
              Padding(
                padding: const EdgeInsets.only(left: AppDimensions.spacingSm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const _FavoritesCoverBadge(),
                    const SizedBox(width: AppDimensions.spacingMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Favoriler',
                            style: textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            countSummary,
                            style: AppTextStyles.duration.copyWith(
                              fontSize: 13.5,
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimensions.spacingMd),
              // Action strip: Shuffle + large Electric Blue circular Play CTA.
              Padding(
                padding: const EdgeInsets.only(left: AppDimensions.spacingSm),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasSongs ? 'Beğendiğin şarkılar' : 'Liste boş',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      onPressed: onShufflePlay != null
                          ? () {
                              HapticFeedback.selectionClick();
                              onShufflePlay!();
                            }
                          : null,
                      tooltip: 'Karıştır',
                      icon: Icon(
                        Icons.shuffle_rounded,
                        size: AppDimensions.iconMd,
                        color: hasSongs
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spacingXs),
                    PressableScale(
                      enabled: hasSongs,
                      pressedScale: 0.94,
                      child: IconButton.filled(
                        onPressed: onPlayAll != null
                            ? () {
                                HapticFeedback.lightImpact();
                                onPlayAll!();
                              }
                            : null,
                        tooltip: 'Favorileri oynat',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          disabledBackgroundColor: AppColors.surfaceElevated,
                          foregroundColor: AppColors.onPrimary,
                          disabledForegroundColor: AppColors.textMuted,
                          fixedSize: const Size.square(52),
                          minimumSize: const Size.square(52),
                        ),
                        icon: const Icon(
                          Icons.play_arrow_rounded,
                          size: 30,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoritesCoverBadge extends StatelessWidget {
  const _FavoritesCoverBadge();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          borderRadius: AppDimensions.borderRadiusMd,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.primary,
              AppColors.primaryDark,
              AppColors.primaryContainer,
            ],
          ),
          border: Border.all(
            color: AppColors.primaryLight.withValues(alpha: 0.28),
          ),
        ),
        child: const Icon(
          Icons.favorite_rounded,
          color: AppColors.onPrimary,
          size: 32,
        ),
      ),
    );
  }
}

class _FavoriteTrackRow extends StatelessWidget {
  const _FavoriteTrackRow({
    super.key,
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onToggleFavorite,
    this.onAddToPlaylist,
    this.onDelete,
  });

  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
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
                  FavoriteHeartButton(
                    isFavorite: true,
                    compact: true,
                    onPressed: onToggleFavorite,
                  ),
                  PopupMenuButton<_FavoriteTrackAction>(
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
                      switch (action) {
                        case _FavoriteTrackAction.playlist:
                          if (onAddToPlaylist != null) onAddToPlaylist!();
                        case _FavoriteTrackAction.removeFavorite:
                          onToggleFavorite();
                        case _FavoriteTrackAction.deleteFromLibrary:
                          if (onDelete != null) onDelete!();
                      }
                    },
                    itemBuilder: (context) => [
                      for (final action in _FavoriteTrackAction.values)
                        if ((action != _FavoriteTrackAction.playlist ||
                                onAddToPlaylist != null) &&
                            (action !=
                                    _FavoriteTrackAction.deleteFromLibrary ||
                                onDelete != null))
                          PopupMenuItem(
                            value: action,
                            child: Row(
                              children: [
                                Icon(
                                  action.icon,
                                  size: AppDimensions.iconSm,
                                  color: action ==
                                          _FavoriteTrackAction.deleteFromLibrary
                                      ? AppColors.error
                                      : null,
                                ),
                                const SizedBox(width: AppDimensions.spacingSm),
                                Text(
                                  action.label,
                                  style: action ==
                                          _FavoriteTrackAction.deleteFromLibrary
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

class _EmptyFavoritesView extends StatelessWidget {
  const _EmptyFavoritesView({required this.onBrowseLibrary});

  final VoidCallback onBrowseLibrary;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.spacingXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: const Icon(
                  Icons.favorite_border_rounded,
                  size: AppDimensions.iconLg,
                  color: AppColors.primaryLight,
                ),
              ),
              const SizedBox(height: AppDimensions.spacingMd),
              Text(
                'Henüz favori şarkın yok',
                style: textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.spacingXs),
              Text(
                'Beğendiğin şarkıların yanındaki kalp ikonuna dokunarak burada toplayabilirsin.',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.spacingLg),
              ElevatedButton.icon(
                onPressed: onBrowseLibrary,
                icon: const Icon(Icons.library_music_rounded),
                label: const Text('Kütüphaneye Git'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
