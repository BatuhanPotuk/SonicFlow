import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../library/domain/song.dart';
import '../home_collection.dart';

/// A collection shortcut with its current song count and optional cover previews.
class QuickAccessEntry {
  const QuickAccessEntry({
    required this.collection,
    required this.count,
    this.previewSongs = const [],
  });

  final HomeCollection collection;
  final int count;
  final List<Song> previewSongs;
}

/// Asymmetric quick-access layout for suggested collections:
/// - Featured horizontal row for Favoriler (with real cover preview thumbnails)
/// - Balanced two-column compact pair for Son Eklenenler & En Çok Çalınanlar
///
/// Avoids the repetitive 3-equal-box template while staying flat and restrained.
class QuickAccessSection extends StatelessWidget {
  const QuickAccessSection({
    super.key,
    required this.entries,
    required this.onTap,
  });

  final List<QuickAccessEntry> entries;
  final ValueChanged<HomeCollection> onTap;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    final featured = entries.first;
    final secondary = entries.skip(1).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Önerilenler'),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.spacingMd,
          ),
          child: Column(
            children: [
              _FeaturedCollectionRow(
                entry: featured,
                onTap: () => onTap(featured.collection),
              ),
              if (secondary.isNotEmpty) ...[
                const SizedBox(height: AppDimensions.spacingXs),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < secondary.length; i++) ...[
                        if (i > 0)
                          const SizedBox(width: AppDimensions.spacingXs),
                        Expanded(
                          child: _CompactCollectionTile(
                            entry: secondary[i],
                            onTap: () => onTap(secondary[i].collection),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FeaturedCollectionRow extends StatelessWidget {
  const _FeaturedCollectionRow({
    required this.entry,
    required this.onTap,
  });

  final QuickAccessEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final previews = entry.previewSongs.take(3).toList();
    const radius = BorderRadius.all(
      Radius.circular(AppDimensions.albumCardRadius),
    );

    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppDimensions.trackRowMinHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.spacingSm,
              vertical: AppDimensions.spacingSm - 2,
            ),
            child: Row(
              children: [
                _CollectionBadge(
                  icon: entry.collection.icon,
                  foreground: AppColors.secondary,
                  background: AppColors.secondaryContainer,
                ),
                const SizedBox(width: AppDimensions.spacingSm),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.collection.label,
                        style: textTheme.titleMedium?.copyWith(fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${entry.count} şarkı',
                        style: textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (previews.isNotEmpty) ...[
                  const SizedBox(width: AppDimensions.spacingXs),
                  _MiniArtworkStack(songs: previews),
                ],
                const SizedBox(width: AppDimensions.spacingXxs),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: AppDimensions.iconSm,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactCollectionTile extends StatelessWidget {
  const _CompactCollectionTile({
    required this.entry,
    required this.onTap,
  });

  final QuickAccessEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    const radius = BorderRadius.all(
      Radius.circular(AppDimensions.albumCardRadius),
    );

    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.spacingSm - 2,
              vertical: AppDimensions.spacingSm - 2,
            ),
            child: Row(
              children: [
                _CollectionBadge(
                  icon: entry.collection.icon,
                  foreground: AppColors.primaryLight,
                  background: AppColors.primaryContainer,
                ),
                const SizedBox(width: AppDimensions.spacingXs + 2),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.collection.label,
                        style: textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${entry.count} şarkı',
                        style: textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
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

class _CollectionBadge extends StatelessWidget {
  const _CollectionBadge({
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: AppDimensions.quickAccessBadgeSize,
        height: AppDimensions.quickAccessBadgeSize,
        decoration: BoxDecoration(
          color: background,
          borderRadius: AppDimensions.borderRadiusSm,
        ),
        child: Icon(
          icon,
          size: AppDimensions.iconSm - 2,
          color: foreground,
        ),
      ),
    );
  }
}

class _MiniArtworkStack extends StatelessWidget {
  const _MiniArtworkStack({required this.songs});

  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    const thumbSize = AppDimensions.quickAccessThumbSize;
    const overlap = 12.0;
    final totalWidth = thumbSize + (songs.length - 1) * (thumbSize - overlap);

    return ExcludeSemantics(
      child: SizedBox(
        width: totalWidth,
        height: thumbSize,
        child: Stack(
          children: [
            for (var i = 0; i < songs.length; i++)
              Positioned(
                left: i * (thumbSize - overlap),
                child: AlbumArtwork(
                  colorIndex: songs[i].artworkIndex,
                  filePath: songs[i].coverPath,
                  assetPath: songs[i].coverAsset,
                  size: thumbSize,
                  borderRadius: const BorderRadius.all(Radius.circular(6)),
                  borderColor: AppColors.surface,
                  borderWidth: 1.5,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
