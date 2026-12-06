import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/album_artwork.dart';
import '../../library/domain/song.dart';
import 'widgets/mini_player.dart';

/// Navigation target for the mini player.
///
/// Day 2 placeholder: shows the selected song's artwork and metadata only.
/// Full controls, seek bar and playback arrive on Day 5–6.
class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key, required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          tooltip: 'Kapat',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Şimdi Çalan'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppDimensions.spacingXl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppDimensions.nowPlayingArtworkMaxWidth,
              ),
              child: Column(
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: Hero(
                      tag: MiniPlayer.heroTagFor(song),
                      child: AlbumArtwork(
                        colorIndex: song.artworkIndex,
                        filePath: song.coverPath,
                        assetPath: song.coverAsset,
                        borderRadius: AppDimensions.borderRadiusLg,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppDimensions.spacingXl),
                  Text(
                    song.title,
                    style: textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppDimensions.spacingXxs),
                  Text(
                    song.artist,
                    style: textTheme.bodyLarge?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppDimensions.spacingXxl),
                  Text(
                    'Oynatıcı kontrolleri ve ilerleme çubuğu 5–6. günde '
                    'bu ekrana eklenecek.',
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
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
