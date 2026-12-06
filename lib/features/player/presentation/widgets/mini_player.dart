import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../library/domain/song.dart';

/// Compact, always-visible player bar shown above the bottom navigation.
///
/// Day 2: visual only. It renders the given [song] and [progress] and
/// forwards taps; no audio is played here.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.song,
    required this.progress,
    required this.onTap,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
    this.isPlaying = false,
  });

  final Song song;

  /// Playback progress in the 0–1 range.
  final double progress;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;

  /// Shared Hero tag so the artwork can fly into the Now Playing screen.
  static String heroTagFor(Song song) => 'mini-player-artwork-${song.id}';

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Material(
      color: AppColors.surface,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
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
                        label: 'Şimdi çalan ekranını aç',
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
                    IconButton(
                      onPressed: onPrevious,
                      tooltip: 'Önceki şarkı',
                      icon: const Icon(Icons.skip_previous_rounded),
                    ),
                    IconButton.filled(
                      onPressed: onPlayPause,
                      tooltip: isPlaying ? 'Duraklat' : 'Oynat',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        fixedSize: const Size.square(
                          AppDimensions.miniPlayerPlayButtonSize,
                        ),
                        minimumSize: const Size.square(
                          AppDimensions.miniPlayerPlayButtonSize,
                        ),
                        tapTargetSize: MaterialTapTargetSize.padded,
                      ),
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          key: ValueKey(isPlaying),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onNext,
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
    );
  }
}
