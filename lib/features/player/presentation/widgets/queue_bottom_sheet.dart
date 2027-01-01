import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../library/domain/song.dart';
import '../../domain/playback_state.dart';
import '../player_controller.dart';
import 'audio_visualizer.dart';

/// Dark modal bottom sheet displaying the active track (with live 3-bar mini
/// equalizer) and the drag-and-drop reorderable playback queue.
class QueueBottomSheet extends StatelessWidget {
  const QueueBottomSheet({
    super.key,
    required this.controller,
  });

  final PlayerController controller;

  static Future<void> show(
    BuildContext context, {
    required PlayerController controller,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => QueueBottomSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final state = controller.state;
          final currentSong = state.currentSong;
          final queue = state.queue;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimensions.spacingSm),
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.border,
                      borderRadius: AppDimensions.borderRadiusFull,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spacingMd,
                  AppDimensions.spacingSm,
                  AppDimensions.spacingXs,
                  AppDimensions.spacingXs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sıradakiler',
                            style: context.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _queueSubtitle(state),
                            style: context.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      tooltip: 'Kapat',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              if (currentSong != null)
                _ActiveQueueBanner(
                  song: currentSong,
                  isPlaying: state.isPlaying,
                  onTogglePlayPause: () {
                    HapticFeedback.lightImpact();
                    controller.togglePlayPause();
                  },
                ),
              const Divider(),
              if (queue.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppDimensions.spacingXl),
                  child: Center(
                    child: Text(
                      'Sırada şarkı yok.',
                      style: context.textTheme.bodyMedium,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ReorderableListView.builder(
                    shrinkWrap: true,
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.symmetric(
                      vertical: AppDimensions.spacingXs,
                    ),
                    itemCount: queue.length,
                    onReorderStart: (_) => HapticFeedback.selectionClick(),
                    onReorderItem: controller.moveQueueItem,
                    proxyDecorator: _buildDraggedProxy,
                    itemBuilder: (context, index) {
                      final song = queue[index];
                      final isCurrent = index == state.currentIndex;
                      return _QueueRowTile(
                        key: ValueKey('queue-item-${song.id}'),
                        song: song,
                        index: index,
                        isCurrent: isCurrent,
                        isPlaying: state.isPlaying,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          controller.playSong(song);
                        },
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  String _queueSubtitle(PlaybackState state) {
    final parts = <String>['${state.queue.length} şarkı'];
    if (state.isShuffleEnabled) parts.add('Karıştırma açık');
    switch (state.repeatMode) {
      case PlaybackRepeatMode.off:
        break;
      case PlaybackRepeatMode.all:
        parts.add('Tekrar: Tümü');
      case PlaybackRepeatMode.one:
        parts.add('Tekrar: Tek şarkı');
    }
    if (parts.length == 1) parts.add('sürükleyerek sırala');
    return parts.join(' · ');
  }

  Widget _buildDraggedProxy(
    Widget child,
    int index,
    Animation<double> animation,
  ) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, proxyChild) {
        final t = Curves.easeOut.transform(animation.value);
        final scale = lerpDouble(1.0, 1.03, t) ?? 1.0;
        return Transform.scale(
          scale: scale,
          child: Material(
            color: AppColors.surfaceElevated,
            elevation: 0,
            borderRadius: AppDimensions.borderRadiusMd,
            shape: RoundedRectangleBorder(
              borderRadius: AppDimensions.borderRadiusMd,
              side: BorderSide(
                color: AppColors.primary.withValues(alpha: 0.7),
                width: 1.2,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: proxyChild,
          ),
        );
      },
      child: child,
    );
  }
}

class _ActiveQueueBanner extends StatelessWidget {
  const _ActiveQueueBanner({
    required this.song,
    required this.isPlaying,
    required this.onTogglePlayPause,
  });

  final Song song;
  final bool isPlaying;
  final VoidCallback onTogglePlayPause;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppDimensions.spacingMd,
        0,
        AppDimensions.spacingMd,
        AppDimensions.spacingSm,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spacingSm,
        vertical: AppDimensions.spacingXs,
      ),
      decoration: BoxDecoration(
        color: AppColors.activeTrackRow,
        borderRadius: AppDimensions.borderRadiusMd,
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Row(
        children: [
          AlbumArtwork(
            colorIndex: song.artworkIndex,
            filePath: song.coverPath,
            assetPath: song.coverAsset,
            size: 42,
            borderRadius: AppDimensions.borderRadiusSm,
          ),
          const SizedBox(width: AppDimensions.spacingSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AudioVisualizer.mini(isPlaying: isPlaying),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        song.title,
                        style: context.textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryLight,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  song.artist,
                  style: context.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton.filled(
            onPressed: onTogglePlayPause,
            tooltip: isPlaying ? 'Duraklat' : 'Oynat',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              fixedSize: const Size.square(38),
              minimumSize: const Size.square(38),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            icon: Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueRowTile extends StatelessWidget {
  const _QueueRowTile({
    super.key,
    required this.song,
    required this.index,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
  });

  final Song song;
  final int index;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isCurrent ? AppColors.activeTrackRow : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppDimensions.trackRowMinHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppDimensions.spacingMd,
              right: AppDimensions.spacingXxs,
              top: AppDimensions.spacingXs - 2,
              bottom: AppDimensions.spacingXs - 2,
            ),
            child: Row(
              children: [
                AlbumArtwork(
                  colorIndex: song.artworkIndex,
                  filePath: song.coverPath,
                  assetPath: song.coverAsset,
                  size: 44,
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
                            AudioVisualizer.mini(isPlaying: isPlaying),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              song.title,
                              style: context.textTheme.titleSmall?.copyWith(
                                color: isCurrent
                                    ? AppColors.primaryLight
                                    : AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        song.artist,
                        style: context.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: const SizedBox(
                    width: AppDimensions.minTouchTarget,
                    height: AppDimensions.minTouchTarget,
                    child: Icon(
                      Icons.drag_handle_rounded,
                      color: AppColors.textSecondary,
                      semanticLabel: 'Sırayı sürükle',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
