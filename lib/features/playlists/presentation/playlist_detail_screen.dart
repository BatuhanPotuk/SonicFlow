import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/extensions/duration_extensions.dart';
import '../../../shared/widgets/album_artwork.dart';
import '../../../shared/widgets/favorite_heart_button.dart';
import '../../favorites/presentation/favorites_controller.dart';
import '../../library/domain/song.dart';
import '../../library/presentation/library_controller.dart';
import '../../player/presentation/player_controller.dart';
import '../../player/presentation/widgets/audio_visualizer.dart';
import '../domain/playlist.dart';
import 'playlists_controller.dart';
import 'widgets/add_songs_to_playlist_sheet.dart';
import 'widgets/playlist_cover_collage.dart';

/// Arguments passed via [AppRouter] when opening [PlaylistDetailScreen].
class PlaylistDetailArgs {
  const PlaylistDetailArgs({
    required this.playlistId,
    required this.playlistsController,
    required this.libraryController,
    required this.playerController,
    required this.onPlayPlaylist,
    required this.onDeletePlaylist,
    required this.onRemoveSongFromPlaylist,
    this.favoritesController,
    this.onToggleFavorite,
  });

  final String playlistId;
  final PlaylistsController playlistsController;
  final LibraryController libraryController;
  final PlayerController playerController;
  final FavoritesController? favoritesController;
  final Future<void> Function(Playlist playlist, {Song? startSong})
      onPlayPlaylist;
  final Future<bool> Function(Playlist playlist) onDeletePlaylist;
  final Future<void> Function(Playlist playlist, Song song)
      onRemoveSongFromPlaylist;
  final ValueChanged<Song>? onToggleFavorite;
}

/// Detail screen for a single playlist: collage artwork, metadata summary,
/// play-all & add-songs controls, delete confirmation, and ordered track list.
class PlaylistDetailScreen extends StatelessWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.args,
  });

  final PlaylistDetailArgs args;

  Future<void> _onAddSongs(BuildContext context, Playlist playlist) async {
    final chosen = await AddSongsToPlaylistSheet.show(
      context,
      playlistName: playlist.name,
      librarySongs: args.libraryController.songs,
      existingSongIds: playlist.songs.map((s) => s.id).toSet(),
    );
    if (chosen == null || chosen.isEmpty || !context.mounted) return;

    final result = await args.playlistsController.addSongs(playlist.id, chosen);
    if (!context.mounted) return;

    final error = args.playlistsController.errorMessage;
    if (error != null) {
      _showSnackBar(context, error);
      args.playlistsController.clearError();
      return;
    }

    if (result != null) {
      _showSnackBar(context, result.toFeedbackMessage(playlist.name));
    }
  }

  Future<void> _onConfirmDelete(BuildContext context, Playlist playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Playlisti Sil'),
        content: Text(
          '"${playlist.name}" çalma listesi silinecek. Kütüphanendeki MP3 dosyaları silinmez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    HapticFeedback.lightImpact();
    final deleted = await args.onDeletePlaylist(playlist);
    if (deleted && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      args.playlistsController,
      args.libraryController,
      args.playerController,
      if (args.favoritesController != null) args.favoritesController!,
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final playlist = args.playlistsController.playlistById(args.playlistId);
        if (playlist == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Playlist')),
            body: const Center(
              child: Text('Bu playlist artık mevcut değil.'),
            ),
          );
        }

        final playerState = args.playerController.state;
        final activeSongId = playerState.currentSong?.id;
        final screenWidth = MediaQuery.sizeOf(context).width;
        final horizontalInset = math.max(
          0.0,
          (screenWidth - AppDimensions.homeMaxContentWidth) / 2,
        );
        final contentPadding = EdgeInsets.symmetric(horizontal: horizontalInset);
        final coverSize = math.min(200.0, screenWidth * 0.48).clamp(140.0, 200.0);

        return Scaffold(
          body: SafeArea(
            top: false,
            child: CustomScrollView(
              slivers: [
                SliverAppBar(
                  pinned: true,
                  title: Text(
                    playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    IconButton(
                      onPressed: () => _onAddSongs(context, playlist),
                      tooltip: 'Şarkı ekle',
                      icon: const Icon(Icons.playlist_add_rounded),
                    ),
                    IconButton(
                      onPressed: () => _onConfirmDelete(context, playlist),
                      tooltip: 'Playlisti sil',
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ),
                SliverPadding(
                  padding: contentPadding,
                  sliver: SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.spacingMd,
                        AppDimensions.spacingSm,
                        AppDimensions.spacingMd,
                        AppDimensions.spacingMd,
                      ),
                      child: Column(
                        children: [
                          PlaylistCoverCollage(
                            coverSongs: playlist.coverSongs,
                            size: coverSize,
                            borderRadius: AppDimensions.borderRadiusLg,
                          ),
                          const SizedBox(height: AppDimensions.spacingMd),
                          Text(
                            playlist.name,
                            style: context.textTheme.headlineSmall,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AppDimensions.spacingXxs),
                          Text(
                            playlist.totalDuration > Duration.zero
                                ? '${playlist.songCount} şarkı · ${playlist.totalDuration.toElapsedClock}'
                                : '${playlist.songCount} şarkı',
                            style: AppTextStyles.duration.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: AppDimensions.spacingMd),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: playlist.isEmpty
                                      ? null
                                      : () {
                                          HapticFeedback.lightImpact();
                                          args.onPlayPlaylist(playlist);
                                        },
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Tümünü Oynat'),
                                ),
                              ),
                              const SizedBox(width: AppDimensions.spacingSm),
                              OutlinedButton.icon(
                                onPressed: () => _onAddSongs(context, playlist),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Şarkı Ekle'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: Divider()),
                if (playlist.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppDimensions.spacingXl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.music_note_outlined,
                              size: AppDimensions.iconXl,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(height: AppDimensions.spacingSm),
                            Text(
                              'Bu playlist henüz boş',
                              style: context.textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppDimensions.spacingXxs),
                            Text(
                              'Kütüphanendeki MP3 şarkılarından ekleyerek dinlemeye başla.',
                              style: context.textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppDimensions.spacingMd),
                            ElevatedButton.icon(
                              onPressed: () => _onAddSongs(context, playlist),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Şarkı Ekle'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: contentPadding,
                    sliver: SliverList.builder(
                      itemCount: playlist.songs.length,
                      itemBuilder: (context, index) {
                        final song = playlist.songs[index];
                        final isCurrent = song.id == activeSongId;
                        final isFav = args.favoritesController
                                ?.isFavorite(song.id) ??
                            song.isFavorite;
                        return _PlaylistTrackRow(
                          key: ValueKey('pl-track-${playlist.id}-${song.id}'),
                          song: song,
                          isCurrent: isCurrent,
                          isPlaying: isCurrent && playerState.isPlaying,
                          isFavorite: isFav,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            args.onPlayPlaylist(playlist, startSong: song);
                          },
                          onToggleFavorite: args.onToggleFavorite != null
                              ? () => args.onToggleFavorite!(song)
                              : null,
                          onRemove: () async {
                            HapticFeedback.selectionClick();
                            await args.onRemoveSongFromPlaylist(playlist, song);
                          },
                        );
                      },
                    ),
                  ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppDimensions.spacingXl),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlaylistTrackRow extends StatelessWidget {
  const _PlaylistTrackRow({
    super.key,
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.isFavorite,
    required this.onTap,
    required this.onRemove,
    this.onToggleFavorite,
  });

  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback? onToggleFavorite;
  final VoidCallback onRemove;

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
                  IconButton(
                    onPressed: onRemove,
                    tooltip: 'Playlistten çıkar',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: AppDimensions.minTouchTarget,
                    ),
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: AppDimensions.iconSm,
                      color: AppColors.textSecondary,
                    ),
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
