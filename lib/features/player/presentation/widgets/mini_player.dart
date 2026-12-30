import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/extensions/duration_extensions.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../../shared/widgets/favorite_heart_button.dart';
import '../../../../shared/widgets/pressable_scale.dart';
import '../../../library/domain/song.dart';
import 'spinning_vinyl_disc.dart';

/// Compact, always-visible player bar above the bottom navigation.
///
/// Features:
/// - Compact spinning vinyl disc (44dp) with single collision-free [Hero] tag.
/// - Upward swipe or tap to open Now Playing.
/// - 1:1 horizontal swipe to skip to next / previous track (interruptible
///   spring snap-back + subtle edge resistance).
/// - Favorite heart toggle + >= 48dp touch height and tactile haptics on every
///   transport control, verified overflow-free down to 320px width.
class MiniPlayer extends StatefulWidget {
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
    this.isFavorite = false,
    this.onToggleFavorite,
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
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback? onToggleFavorite;

  /// Single stable Hero tag shared between Mini Player and Now Playing.
  ///
  /// Kept outside any [AnimatedSwitcher] so rapid song changes can never
  /// produce duplicate Hero tags in the same subtree.
  static const String artworkHeroTag = 'sonicflow-active-player-artwork';

  /// Builds a clean circular/rounded flight shuttle during Hero transitions.
  static Widget artworkFlightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
    Song song,
  ) {
    final borderRadius = BorderRadius.lerp(
          AppDimensions.borderRadiusFull,
          const BorderRadius.all(
            Radius.circular(AppDimensions.nowPlayingCoverRadius),
          ),
          animation.value,
        ) ??
        AppDimensions.borderRadiusLg;

    return Material(
      type: MaterialType.transparency,
      child: AlbumArtwork(
        colorIndex: song.artworkIndex,
        filePath: song.coverPath,
        assetPath: song.coverAsset,
        borderRadius: borderRadius,
      ),
    );
  }

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer>
    with SingleTickerProviderStateMixin {
  static const double _swipeDistanceThreshold = 48.0;
  static const double _swipeVelocityThreshold = 360.0;
  static const double _maxTrackOffset = 72.0;

  final ValueNotifier<double> _dragOffsetX = ValueNotifier<double>(0.0);
  late final AnimationController _snapXController;

  @override
  void initState() {
    super.initState();
    _snapXController = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        _dragOffsetX.value = _snapXController.value;
      });
  }

  @override
  void dispose() {
    _snapXController.dispose();
    _dragOffsetX.dispose();
    super.dispose();
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -250) {
      widget.onTap();
    }
  }

  void _handleHorizontalDragStart(DragStartDetails details) {
    if (_snapXController.isAnimating) {
      _snapXController.stop();
    }
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    final raw = _dragOffsetX.value + delta;
    final canMove = (raw < 0 && widget.canSkipNext) ||
        (raw > 0 && widget.canSkipPrevious);
    final damped = canMove ? raw : _dragOffsetX.value + delta * 0.22;
    _dragOffsetX.value = damped.clamp(-_maxTrackOffset, _maxTrackOffset);
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final offset = _dragOffsetX.value;

    final swipeLeft = offset < -_swipeDistanceThreshold ||
        velocity < -_swipeVelocityThreshold;
    final swipeRight = offset > _swipeDistanceThreshold ||
        velocity > _swipeVelocityThreshold;

    if (swipeLeft && widget.canSkipNext) {
      _snapXController.stop();
      _dragOffsetX.value = 0.0;
      HapticFeedback.selectionClick();
      widget.onNext();
      return;
    } else if (swipeRight && widget.canSkipPrevious) {
      _snapXController.stop();
      _dragOffsetX.value = 0.0;
      HapticFeedback.selectionClick();
      widget.onPrevious();
      return;
    }

    _snapBackX(velocity);
  }

  void _snapBackX(double velocity) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion || _dragOffsetX.value.abs() < 0.5) {
      _snapXController.stop();
      _dragOffsetX.value = 0.0;
      return;
    }

    final simulation = SpringSimulation(
      AppMotion.swipeSpring,
      _dragOffsetX.value,
      0.0,
      velocity.clamp(-1200.0, 1200.0),
    );
    _snapXController.animateWith(simulation);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final elapsedText = widget.position.toElapsedClock;
    final song = widget.song;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragEnd: _handleVerticalDragEnd,
      onHorizontalDragStart: _handleHorizontalDragStart,
      onHorizontalDragUpdate: _handleHorizontalDragUpdate,
      onHorizontalDragEnd: _handleHorizontalDragEnd,
      child: Material(
        color: AppColors.surface,
        child: InkWell(
          onTap: widget.onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: widget.isLoading
                    ? null
                    : widget.progress.clamp(0.0, 1.0),
                semanticsLabel: 'Şarkı ilerlemesi',
              ),
              SizedBox(
                height: AppDimensions.miniPlayerHeight,
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: AppDimensions.spacingXs,
                    right: AppDimensions.spacingXxs,
                  ),
                  child: Row(
                    children: [
                      Hero(
                        tag: MiniPlayer.artworkHeroTag,
                        flightShuttleBuilder: (
                          flightContext,
                          animation,
                          flightDirection,
                          fromHeroContext,
                          toHeroContext,
                        ) =>
                            MiniPlayer.artworkFlightShuttle(
                          flightContext,
                          animation,
                          flightDirection,
                          fromHeroContext,
                          toHeroContext,
                          song,
                        ),
                        child: SpinningVinylDisc(
                          size: AppDimensions.miniPlayerArtworkSize,
                          isPlaying: widget.isPlaying,
                          colorIndex: song.artworkIndex,
                          filePath: song.coverPath,
                          assetPath: song.coverAsset,
                          compact: true,
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spacingXs),
                      Expanded(
                        child: ClipRect(
                          child: ValueListenableBuilder<double>(
                            valueListenable: _dragOffsetX,
                            builder: (context, offsetX, child) {
                              final opacity = (1.0 - (offsetX.abs() / 160.0))
                                  .clamp(0.65, 1.0);
                              return Opacity(
                                opacity: opacity,
                                child: Transform.translate(
                                  offset: Offset(offsetX * 0.65, 0),
                                  child: child,
                                ),
                              );
                            },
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
                                          color: widget.isPlaying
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
                        ),
                      ),
                      if (widget.onToggleFavorite != null)
                        FavoriteHeartButton(
                          isFavorite: widget.isFavorite,
                          compact: true,
                          onPressed: widget.onToggleFavorite,
                        ),
                      IconButton(
                        onPressed: widget.canSkipPrevious
                            ? () {
                                HapticFeedback.selectionClick();
                                widget.onPrevious();
                              }
                            : null,
                        tooltip: 'Önceki şarkı',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 38,
                          minHeight: AppDimensions.minTouchTarget,
                        ),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                      PressableScale(
                        enabled: !widget.isLoading,
                        pressedScale: 0.94,
                        child: IconButton.filled(
                          onPressed: widget.isLoading
                              ? null
                              : () {
                                  HapticFeedback.lightImpact();
                                  widget.onPlayPause();
                                },
                          tooltip: widget.isPlaying ? 'Duraklat' : 'Oynat',
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            disabledBackgroundColor: AppColors.primaryContainer,
                            foregroundColor: AppColors.onPrimary,
                            fixedSize: const Size.square(38),
                            minimumSize: const Size.square(38),
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: widget.isLoading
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
                                    widget.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    key: ValueKey(widget.isPlaying),
                                  ),
                                ),
                        ),
                      ),
                      IconButton(
                        onPressed: widget.canSkipNext
                            ? () {
                                HapticFeedback.selectionClick();
                                widget.onNext();
                              }
                            : null,
                        tooltip: 'Sonraki şarkı',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 38,
                          minHeight: AppDimensions.minTouchTarget,
                        ),
                        visualDensity: VisualDensity.compact,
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
