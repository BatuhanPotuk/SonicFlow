import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/extensions/duration_extensions.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../../shared/widgets/pressable_scale.dart';
import '../../../library/domain/song.dart';

/// Compact, always-visible player bar above the bottom navigation.
///
/// Reflects live playback state, supports tap or upward swipe to open
/// Now Playing, and provides >= 48dp touch targets for every control.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.song,
    required this.position,
    required this.duration,
    required this.progress,
    required this.isPlaying,
    required this.isLoading,
    required this.canSkipPrevious,
    required this.canSkipNext,
    required this.onTap,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
  });

  final Song song;
  final Duration position;
  final Duration duration;

  /// Playback progress in the `[0.0, 1.0]` range.
  final double progress;
  final bool isPlaying;
  final bool isLoading;
  final bool canSkipPrevious;
  final bool canSkipNext;
  final VoidCallback onTap;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;

  /// Shared Hero tag so the artwork flies smoothly into Now Playing.
  static String heroTagFor(Song song) => 'mini-player-artwork-${song.id}';

  void _handleVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -250) {
      onTap();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final elapsedText = position.toElapsedClock;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragEnd: _handleVerticalDragEnd,
      child: Material(
        color: AppColors.surface,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: isLoading ? null : progress.clamp(0.0, 1.0),
                semanticsLabel: 'Şarkı ilerlemesi',
              ),
              SizedBox(
                height: AppDimensions.miniPlayerHeight,
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: AppDimensions.spacingSm,
                    right: AppDimensions.spacingXxs,
                  ),
                  child: Row(
                    children: [
                      Hero(
                        tag: heroTagFor(song),
                        child: AlbumArtwork(
                          colorIndex: song.artworkIndex,
                          filePath: song.coverPath,
                          assetPath: song.coverAsset,
                          size: AppDimensions.miniPlayerArtworkSize,
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spacingSm),
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: 'Şimdi çalınıyor ekranını aç',
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                style: textTheme.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      song.artist,
                                      style: textTheme.bodySmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const Text(
                                    ' · ',
                                    style: AppTextStyles.bodySmall,
                                  ),
                                  Text(
                                    elapsedText,
                                    style: AppTextStyles.duration.copyWith(
                                      fontSize: 11.5,
                                      color: isPlaying
                                          ? AppColors.secondary
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: canSkipPrevious ? onPrevious : null,
                        tooltip: 'Önceki şarkı',
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                      PressableScale(
                        enabled: !isLoading,
                        pressedScale: 0.94,
                        child: IconButton.filled(
                          onPressed: isLoading ? null : onPlayPause,
                          tooltip: isPlaying ? 'Duraklat' : 'Oynat',
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            disabledBackgroundColor: AppColors.primaryContainer,
                            foregroundColor: AppColors.onPrimary,
                            fixedSize: const Size.square(
                              AppDimensions.miniPlayerPlayButtonSize,
                            ),
                            minimumSize: const Size.square(
                              AppDimensions.miniPlayerPlayButtonSize,
                            ),
                            tapTargetSize: MaterialTapTargetSize.padded,
                          ),
                          icon: isLoading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.onPrimary,
                                  ),
                                )
                              : AnimatedSwitcher(
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : AppMotion.stateChange,
                                  switchInCurve: AppMotion.easeOut,
                                  switchOutCurve: AppMotion.easeOut,
                                  child: Icon(
                                    isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    key: ValueKey(isPlaying),
                                  ),
                                ),
                        ),
                      ),
                      IconButton(
                        onPressed: canSkipNext ? onNext : null,
                        tooltip: 'Sonraki şarkı',
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
