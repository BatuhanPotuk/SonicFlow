import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Album cover with crisp dark-mode framing and an understated default cover.
///
/// Renders [assetPath] or [image] when provided; if missing or unreadable,
/// falls back to a calm neutral disc cover rather than bright generic tiles.
class AlbumArtwork extends StatelessWidget {
  const AlbumArtwork({
    super.key,
    required this.colorIndex,
    this.assetPath,
    this.size,
    this.borderRadius = AppDimensions.borderRadiusSm,
    this.image,
    this.borderColor = AppColors.artworkBorder,
    this.borderWidth = AppDimensions.borderWidth,
  });

  final int colorIndex;
  final String? assetPath;

  /// Fixed square size. When null the artwork fills its parent constraints.
  final double? size;
  final BorderRadius borderRadius;
  final ImageProvider? image;
  final Color borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final fallback = _DefaultArtworkFallback(
      accentColor: AppColors.artworkColor(colorIndex),
    );
    final Widget content = _buildImage(context, fallback);

    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildImage(BuildContext context, Widget fallback) {
    final provider = image;
    if (provider != null) {
      return Image(
        image: provider,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    final path = assetPath;
    if (path != null) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final cacheSide = size != null ? (size! * dpr).round() : null;
      return Image.asset(
        path,
        fit: BoxFit.cover,
        cacheWidth: cacheSide,
        cacheHeight: cacheSide,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return fallback;
  }
}

class _DefaultArtworkFallback extends StatelessWidget {
  const _DefaultArtworkFallback({required this.accentColor});

  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.artworkPlaceholderBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.biggest.shortestSide;
          final ringSize = side * 0.62;
          return Center(
            child: Container(
              width: ringSize,
              height: ringSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accentColor.withValues(alpha: 0.14),
                border: Border.all(
                  color: AppColors.artworkPlaceholderRing,
                  width: AppDimensions.borderWidth,
                ),
              ),
              child: Icon(
                Icons.album_outlined,
                size: side * 0.34,
                color: AppColors.artworkPlaceholderIcon,
              ),
            ),
          );
        },
      ),
    );
  }
}
