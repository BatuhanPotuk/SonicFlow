import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/theme.dart';
import '../../../core/utils/file_name_formatter.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/album_artwork.dart';
import '../../../shared/widgets/favorite_heart_button.dart';
import '../../favorites/presentation/favorites_controller.dart';
import '../../library/domain/song.dart';
import '../data/artwork_color_extractor.dart';
import '../domain/playback_state.dart';
import 'player_controller.dart';
import 'widgets/audio_visualizer.dart';
import 'widgets/mini_player.dart';
import 'widgets/playback_controls.dart';
import 'widgets/playback_seek_bar.dart';
import 'widgets/queue_bottom_sheet.dart';
import 'widgets/spinning_vinyl_disc.dart';

/// Optional typed arguments for opening [NowPlayingScreen] with live Favorites
/// synchronization alongside [PlayerController].
class NowPlayingArgs {
  const NowPlayingArgs({
    required this.controller,
    this.favoritesController,
    this.onToggleFavorite,
  });

  final PlayerController controller;
  final FavoritesController? favoritesController;
  final ValueChanged<Song>? onToggleFavorite;
}

/// Full-screen Now Playing view synchronized with the single [PlayerController].
///
/// Features:
/// - Tap artwork to toggle between rounded square cover (20px) and matte-black
///   spinning vinyl disc with tonearm.
/// - 1:1 horizontal swipe on artwork to change track with adjacent-cover peek
///   and directional choreography.
/// - 1:1 vertical drag-to-minimize with interruptible [SpringSimulation]
///   snap-back and [PopScope] back-button safety.
/// - WCAG-safe dynamic dark background tint derived from real album artwork.
/// - Minimal [AudioVisualizer.waveform], halo scrubbing [PlaybackSeekBar],
///   favorite toggle, haptic feedback, and drag-and-drop [QueueBottomSheet].
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({
    super.key,
    required this.controller,
    this.favoritesController,
    this.onToggleFavorite,
  });

  final PlayerController controller;
  final FavoritesController? favoritesController;
  final ValueChanged<Song>? onToggleFavorite;

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen>
    with TickerProviderStateMixin {
  static const double _dismissDistanceThreshold = 120.0;
  static const double _dismissVelocityThreshold = 550.0;
  static const double _swipeTrackThreshold = 68.0;
  static const double _swipeTrackVelocity = 420.0;

  final ValueNotifier<double> _dragOffsetY = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _dragOffsetX = ValueNotifier<double>(0.0);
  late final AnimationController _snapYController;
  late final AnimationController _snapXController;

  bool _isVinylMode = false;
  bool _isDismissing = false;
  int _slideDirection = 1;
  String? _lastSongId;
  int _lastSongIndex = -1;
  Color? _ambientTint;
  int _paletteRequestToken = 0;

  @override
  void initState() {
    super.initState();
    _snapYController = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        _dragOffsetY.value = _snapYController.value;
      });
    _snapXController = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        _dragOffsetX.value = _snapXController.value;
      });

    widget.controller.addListener(_onControllerChanged);
    _syncTrackMetadata(initial: true);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _snapYController.dispose();
    _snapXController.dispose();
    _dragOffsetY.dispose();
    _dragOffsetX.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    _syncTrackMetadata(initial: false);
  }

  void _syncTrackMetadata({required bool initial}) {
    final state = widget.controller.state;
    final song = state.currentSong;
    final songId = song?.id;
    if (!initial && songId == _lastSongId) return;

    if (!initial && _lastSongIndex >= 0 && state.currentIndex >= 0) {
      _slideDirection = state.currentIndex >= _lastSongIndex ? 1 : -1;
    }
    _lastSongId = songId;
    _lastSongIndex = state.currentIndex;

    _resolveAmbientTint(song);
  }

  Future<void> _resolveAmbientTint(Song? song) async {
    final token = ++_paletteRequestToken;
    if (song == null ||
        ((song.coverPath == null || song.coverPath!.isEmpty) &&
            (song.coverAsset == null || song.coverAsset!.isEmpty))) {
      if (mounted && _ambientTint != null) {
        setState(() => _ambientTint = null);
      }
      return;
    }

    final extracted = await ArtworkColorExtractor.extractTint(
      filePath: song.coverPath,
      assetPath: song.coverAsset,
    );
    if (!mounted || token != _paletteRequestToken) return;
    if (extracted != _ambientTint) {
      setState(() => _ambientTint = extracted);
    }
  }

  void _cancelActiveGestures() {
    if (_snapYController.isAnimating) _snapYController.stop();
    if (_snapXController.isAnimating) _snapXController.stop();
    _dragOffsetY.value = 0.0;
    _dragOffsetX.value = 0.0;
  }

  void _requestClose() {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    _cancelActiveGestures();
    Navigator.of(context).maybePop();
  }

  // ---------------------------------------------------------------------------
  // Vertical 1:1 Drag-to-Minimize with SpringSimulation
  // ---------------------------------------------------------------------------

  void _onVerticalDragStart(DragStartDetails details) {
    if (_isDismissing) return;
    if (_snapYController.isAnimating) {
      _snapYController.stop();
    }
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_isDismissing) return;
    final delta = details.primaryDelta ?? 0;
    final next = _dragOffsetY.value + delta;
    if (next < 0) {
      _dragOffsetY.value = next * 0.16;
    } else {
      _dragOffsetY.value = next;
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_isDismissing) return;
    final velocity = details.primaryVelocity ?? 0;
    if (_dragOffsetY.value > _dismissDistanceThreshold ||
        velocity > _dismissVelocityThreshold) {
      _requestClose();
      return;
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _dragOffsetY.value = 0.0;
      return;
    }

    final simulation = SpringSimulation(
      AppMotion.dismissSpring,
      _dragOffsetY.value,
      0.0,
      velocity.clamp(-1800.0, 1800.0),
    );
    _snapYController.animateWith(simulation);
  }

  // ---------------------------------------------------------------------------
  // Horizontal 1:1 Swipe on Artwork to Skip Next / Previous
  // ---------------------------------------------------------------------------

  void _onHorizontalDragStart(DragStartDetails details) {
    if (_snapXController.isAnimating) {
      _snapXController.stop();
    }
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details, PlaybackState state) {
    final delta = details.primaryDelta ?? 0;
    final raw = _dragOffsetX.value + delta;
    final canSkipPrev = state.hasPrevious || state.position > Duration.zero;
    final canMove = (raw < 0 && state.hasNext) || (raw > 0 && canSkipPrev);
    final next = canMove ? raw : _dragOffsetX.value + delta * 0.22;
    _dragOffsetX.value = next.clamp(-200.0, 200.0);
  }

  void _onHorizontalDragEnd(DragEndDetails details, PlaybackState state) {
    final velocity = details.primaryVelocity ?? 0;
    final offset = _dragOffsetX.value;
    final canSkipPrev = state.hasPrevious || state.position > Duration.zero;

    final swipedLeft =
        offset < -_swipeTrackThreshold || velocity < -_swipeTrackVelocity;
    final swipedRight =
        offset > _swipeTrackThreshold || velocity > _swipeTrackVelocity;

    if (swipedLeft && state.hasNext) {
      _slideDirection = 1;
      _snapXController.stop();
      _dragOffsetX.value = 0.0;
      HapticFeedback.selectionClick();
      widget.controller.skipToNext();
      return;
    } else if (swipedRight && canSkipPrev) {
      _slideDirection = -1;
      _snapXController.stop();
      _dragOffsetX.value = 0.0;
      HapticFeedback.selectionClick();
      widget.controller.skipToPrevious();
      return;
    }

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
      velocity.clamp(-1600.0, 1600.0),
    );
    _snapXController.animateWith(simulation);
  }

  void _toggleVinylMode() {
    HapticFeedback.selectionClick();
    setState(() => _isVinylMode = !_isVinylMode);
  }

  void _openQueueSheet() {
    HapticFeedback.selectionClick();
    QueueBottomSheet.show(context, controller: widget.controller);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final targetTint = _ambientTint ?? AppColors.background;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _isDismissing = true;
          _cancelActiveGestures();
        }
      },
      child: ListenableBuilder(
        listenable: widget.favoritesController != null
            ? Listenable.merge([widget.controller, widget.favoritesController!])
            : widget.controller,
        builder: (context, _) {
          final state = widget.controller.state;
          final song = state.currentSong;
          final isFavorite = song != null &&
              (widget.favoritesController?.isFavorite(song.id) ??
                  song.isFavorite);

          return ValueListenableBuilder<double>(
            valueListenable: _dragOffsetY,
            builder: (context, offsetY, child) {
              final dragProgress = (offsetY / 360.0).clamp(0.0, 1.0);
              final bgOpacity = (1.0 - dragProgress * 0.45).clamp(0.55, 1.0);

              return ColoredBox(
                color: AppColors.background.withValues(alpha: bgOpacity),
                child: Transform.translate(
                  offset: Offset(0, offsetY),
                  child: child,
                ),
              );
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragStart: _onVerticalDragStart,
              onVerticalDragUpdate: _onVerticalDragUpdate,
              onVerticalDragEnd: _onVerticalDragEnd,
              child: Scaffold(
                backgroundColor: AppColors.background,
                body: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: targetTint),
                  duration: reduceMotion
                      ? Duration.zero
                      : AppMotion.backgroundTransition,
                  curve: AppMotion.easeOut,
                  builder: (context, animatedTint, child) {
                    final wash = animatedTint ?? AppColors.background;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.0, -0.58),
                          radius: 1.15,
                          colors: [
                            wash,
                            AppColors.background,
                          ],
                          stops: const [0.0, 0.85],
                        ),
                      ),
                      child: child,
                    );
                  },
                  child: SafeArea(
                    child: Column(
                      children: [
                        _NowPlayingTopBar(
                          onClose: _requestClose,
                        ),
                        Expanded(
                          child: song == null
                              ? _EmptyNowPlaying(onClose: _requestClose)
                              : _NowPlayingBody(
                                  song: song,
                                  state: state,
                                  controller: widget.controller,
                                  isFavorite: isFavorite,
                                  onToggleFavorite:
                                      widget.onToggleFavorite != null
                                          ? () =>
                                              widget.onToggleFavorite!(song)
                                          : null,
                                  onOpenQueue: state.queue.isNotEmpty
                                      ? _openQueueSheet
                                      : null,
                                  isVinylMode: _isVinylMode,
                                  slideDirection: _slideDirection,
                                  dragOffsetX: _dragOffsetX,
                                  reduceMotion: reduceMotion,
                                  onToggleVinylMode: _toggleVinylMode,
                                  onHorizontalDragStart:
                                      _onHorizontalDragStart,
                                  onHorizontalDragUpdate: (d) =>
                                      _onHorizontalDragUpdate(d, state),
                                  onHorizontalDragEnd: (d) =>
                                      _onHorizontalDragEnd(d, state),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NowPlayingTopBar extends StatelessWidget {
  const _NowPlayingTopBar({
    required this.onClose,
  });

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spacingXs,
        vertical: AppDimensions.spacingXxs,
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
            tooltip: 'Kapat',
            onPressed: onClose,
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 34,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: const BoxDecoration(
                      color: AppColors.border,
                      borderRadius: AppDimensions.borderRadiusFull,
                    ),
                  ),
                ),
                Text(
                  'Şimdi Çalınıyor',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppDimensions.minTouchTarget),
        ],
      ),
    );
  }
}

class _NowPlayingBody extends StatelessWidget {
  const _NowPlayingBody({
    required this.song,
    required this.state,
    required this.controller,
    required this.isFavorite,
    required this.isVinylMode,
    required this.slideDirection,
    required this.dragOffsetX,
    required this.reduceMotion,
    required this.onToggleVinylMode,
    required this.onHorizontalDragStart,
    required this.onHorizontalDragUpdate,
    required this.onHorizontalDragEnd,
    this.onToggleFavorite,
    this.onOpenQueue,
  });

  final Song song;
  final PlaybackState state;
  final PlayerController controller;
  final bool isFavorite;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onOpenQueue;
  final bool isVinylMode;
  final int slideDirection;
  final ValueNotifier<double> dragOffsetX;
  final bool reduceMotion;
  final VoidCallback onToggleVinylMode;
  final GestureDragStartCallback onHorizontalDragStart;
  final GestureDragUpdateCallback onHorizontalDragUpdate;
  final GestureDragEndCallback onHorizontalDragEnd;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final showAlbum = song.album.trim().isNotEmpty &&
        song.album != FileNameFormatter.unknownAlbum;
    final canStop = state.isPlaying || state.position > Duration.zero;
    final canSkipPrev = state.hasPrevious || state.position > Duration.zero;

    final prevSong = state.currentIndex > 0
        ? state.queue[state.currentIndex - 1]
        : (state.repeatMode == PlaybackRepeatMode.all && state.queue.length > 1
            ? state.queue.last
            : null);
    final nextSong = state.currentIndex >= 0 &&
            state.currentIndex < state.queue.length - 1
        ? state.queue[state.currentIndex + 1]
        : (state.repeatMode == PlaybackRepeatMode.all && state.queue.length > 1
            ? state.queue.first
            : null);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxArtworkSide = math.min(
          AppDimensions.nowPlayingArtworkMaxWidth,
          math.min(
            constraints.maxWidth - AppDimensions.spacingXxl,
            constraints.maxHeight * 0.36,
          ),
        ).clamp(140.0, AppDimensions.nowPlayingArtworkMaxWidth);

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.spacingXl,
            AppDimensions.spacingXs,
            AppDimensions.spacingXl,
            AppDimensions.spacingMd,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ArtworkSwipeStage(
                    song: song,
                    previousSong: prevSong,
                    nextSong: nextSong,
                    side: maxArtworkSide,
                    isPlaying: state.isPlaying,
                    isVinylMode: isVinylMode,
                    slideDirection: slideDirection,
                    dragOffsetX: dragOffsetX,
                    reduceMotion: reduceMotion,
                    onTap: onToggleVinylMode,
                    onHorizontalDragStart: onHorizontalDragStart,
                    onHorizontalDragUpdate: onHorizontalDragUpdate,
                    onHorizontalDragEnd: onHorizontalDragEnd,
                  ),
                  const SizedBox(height: AppDimensions.spacingMd),
                  // Row 1 — Track Info (Left: Title + Artist, Right: Favorites Heart)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : AppMotion.trackSlide,
                          switchInCurve: AppMotion.easeOut,
                          switchOutCurve: AppMotion.easeOut,
                          transitionBuilder: (child, animation) {
                            if (reduceMotion) {
                              return FadeTransition(
                                opacity: animation,
                                child: child,
                              );
                            }
                            final isIncoming =
                                child.key == ValueKey('meta-${song.id}');
                            final startX = isIncoming
                                ? 0.08 * slideDirection
                                : -0.08 * slideDirection;
                            final offset = Tween<Offset>(
                              begin: Offset(startX, 0),
                              end: Offset.zero,
                            ).animate(animation);
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: offset,
                                child: child,
                              ),
                            );
                          },
                          child: SizedBox(
                            key: ValueKey('meta-${song.id}'),
                            width: double.infinity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  song.title,
                                  style: textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                  textAlign: TextAlign.start,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  showAlbum
                                      ? '${song.artist} · ${song.album}'
                                      : song.artist,
                                  style: textTheme.bodyLarge?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                  textAlign: TextAlign.start,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (onToggleFavorite != null) ...[
                        const SizedBox(width: AppDimensions.spacingXs),
                        FavoriteHeartButton(
                          isFavorite: isFavorite,
                          iconSize: AppDimensions.iconMd,
                          onPressed: onToggleFavorite,
                        ),
                      ],
                    ],
                  ),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: AppDimensions.spacingSm),
                    _InlineErrorBanner(
                      message: state.errorMessage!,
                      onDismiss: controller.clearError,
                    ),
                  ],
                  const SizedBox(height: AppDimensions.spacingMd),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.spacingSm,
                    ),
                    child: AudioVisualizer.waveform(
                      isPlaying: state.isPlaying,
                      progress: state.progress,
                    ),
                  ),
                  const SizedBox(height: AppDimensions.spacingXxs),
                  // Row 2 — Seek Bar with Tabular Elapsed / Total Durations
                  PlaybackSeekBar(
                    position: state.position,
                    duration: state.effectiveDuration,
                    enabled: !state.isLoading,
                    onSeek: controller.seek,
                  ),
                  const SizedBox(height: AppDimensions.spacingSm),
                  // Row 3 — Primary 5-Button Control Bar (Shuffle, Prev, Play, Next, Repeat)
                  PlaybackControls(
                    isPlaying: state.isPlaying,
                    isLoading: state.isLoading,
                    canSkipPrevious: canSkipPrev,
                    canSkipNext: state.hasNext,
                    isShuffleEnabled: state.isShuffleEnabled,
                    repeatMode: state.repeatMode,
                    onToggleShuffle: controller.toggleShuffle,
                    onPrevious: controller.skipToPrevious,
                    onPlayPause: controller.togglePlayPause,
                    onNext: controller.skipToNext,
                    onCycleRepeat: controller.cycleRepeatMode,
                  ),
                  const SizedBox(height: AppDimensions.spacingXs),
                  // Row 4 — Bottom Utility Bar (Left: Stop, Right: Queue)
                  _NowPlayingBottomRow(
                    canStop: canStop,
                    onStop: controller.stop,
                    onOpenQueue: onOpenQueue,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NowPlayingBottomRow extends StatelessWidget {
  const _NowPlayingBottomRow({
    required this.canStop,
    required this.onStop,
    this.onOpenQueue,
  });

  final bool canStop;
  final VoidCallback onStop;
  final VoidCallback? onOpenQueue;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          onPressed: canStop
              ? () {
                  HapticFeedback.selectionClick();
                  onStop();
                }
              : null,
          tooltip: 'Durdur',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(
            minWidth: AppDimensions.minTouchTarget,
            minHeight: AppDimensions.minTouchTarget,
          ),
          icon: const Icon(Icons.stop_circle_outlined),
          iconSize: AppDimensions.iconMd,
          color: AppColors.textSecondary,
          disabledColor: AppColors.textMuted.withValues(alpha: 0.4),
        ),
        IconButton(
          onPressed: onOpenQueue,
          tooltip: 'Sıradakiler',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(
            minWidth: AppDimensions.minTouchTarget,
            minHeight: AppDimensions.minTouchTarget,
          ),
          icon: const Icon(Icons.queue_music_rounded),
          iconSize: AppDimensions.iconMd,
          color: AppColors.textSecondary,
          disabledColor: AppColors.textMuted.withValues(alpha: 0.4),
        ),
      ],
    );
  }
}

class _ArtworkSwipeStage extends StatelessWidget {
  const _ArtworkSwipeStage({
    required this.song,
    required this.previousSong,
    required this.nextSong,
    required this.side,
    required this.isPlaying,
    required this.isVinylMode,
    required this.slideDirection,
    required this.dragOffsetX,
    required this.reduceMotion,
    required this.onTap,
    required this.onHorizontalDragStart,
    required this.onHorizontalDragUpdate,
    required this.onHorizontalDragEnd,
  });

  final Song song;
  final Song? previousSong;
  final Song? nextSong;
  final double side;
  final bool isPlaying;
  final bool isVinylMode;
  final int slideDirection;
  final ValueNotifier<double> dragOffsetX;
  final bool reduceMotion;
  final VoidCallback onTap;
  final GestureDragStartCallback onHorizontalDragStart;
  final GestureDragUpdateCallback onHorizontalDragUpdate;
  final GestureDragEndCallback onHorizontalDragEnd;

  @override
  Widget build(BuildContext context) {
    const coverRadius = BorderRadius.all(
      Radius.circular(AppDimensions.nowPlayingCoverRadius),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onHorizontalDragStart: onHorizontalDragStart,
      onHorizontalDragUpdate: onHorizontalDragUpdate,
      onHorizontalDragEnd: onHorizontalDragEnd,
      child: Semantics(
        button: true,
        label: isVinylMode
            ? 'Albüm kapağı görünümüne geç'
            : 'Dönen plak görünümüne geç',
        hint: 'Şarkı değiştirmek için sola veya sağa kaydırın',
        child: SizedBox(
          width: side,
          height: side,
          child: ValueListenableBuilder<double>(
            valueListenable: dragOffsetX,
            builder: (context, offsetX, child) {
              final peekSong = offsetX < -8
                  ? nextSong
                  : (offsetX > 8 ? previousSong : null);
              final peekProgress = (offsetX.abs() / 140.0).clamp(0.0, 1.0);

              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // Subtle adjacent-track cover peek while swiping left/right.
                  if (peekSong != null && peekProgress > 0.04)
                    Opacity(
                      opacity: (peekProgress * 0.48).clamp(0.0, 0.48),
                      child: Transform.scale(
                        scale: 0.88 + peekProgress * 0.07,
                        child: AlbumArtwork(
                          colorIndex: peekSong.artworkIndex,
                          filePath: peekSong.coverPath,
                          assetPath: peekSong.coverAsset,
                          size: side,
                          borderRadius: coverRadius,
                        ),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(offsetX, 0),
                    child: child,
                  ),
                ],
              );
            },
            child: AnimatedScale(
              scale: (isPlaying || reduceMotion) ? 1.0 : 0.94,
              duration:
                  reduceMotion ? Duration.zero : AppMotion.artworkScale,
              curve: AppMotion.easeOut,
              child: Hero(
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
                child: AnimatedSwitcher(
                  duration:
                      reduceMotion ? Duration.zero : AppMotion.trackSlide,
                  switchInCurve: AppMotion.easeOut,
                  switchOutCurve: AppMotion.easeOut,
                  transitionBuilder: (child, animation) {
                    if (reduceMotion) {
                      return FadeTransition(opacity: animation, child: child);
                    }
                    final isIncoming = child.key == ValueKey('art-${song.id}');
                    final startX = isIncoming
                        ? 0.14 * slideDirection
                        : -0.14 * slideDirection;
                    final slide = Tween<Offset>(
                      begin: Offset(startX, 0),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: slide, child: child),
                    );
                  },
                  child: AnimatedSwitcher(
                    key: ValueKey('art-${song.id}'),
                    duration:
                        reduceMotion ? Duration.zero : AppMotion.vinylMorph,
                    switchInCurve: AppMotion.easeOut,
                    switchOutCurve: AppMotion.easeOut,
                    transitionBuilder: (child, animation) {
                      if (reduceMotion) {
                        return FadeTransition(opacity: animation, child: child);
                      }
                      final scale = Tween<double>(begin: 0.94, end: 1.0)
                          .animate(animation);
                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(scale: scale, child: child),
                      );
                    },
                    child: isVinylMode
                        ? Stack(
                            key: const ValueKey('mode-vinyl'),
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              SpinningVinylDisc(
                                size: side,
                                isPlaying: isPlaying,
                                colorIndex: song.artworkIndex,
                                filePath: song.coverPath,
                                assetPath: song.coverAsset,
                              ),
                              Positioned(
                                top: 4,
                                right: -4,
                                child: VinylTonearm(
                                  isPlaying: isPlaying,
                                  discSize: side,
                                ),
                              ),
                            ],
                          )
                        : AlbumArtwork(
                            key: const ValueKey('mode-cover'),
                            colorIndex: song.artworkIndex,
                            filePath: song.coverPath,
                            assetPath: song.coverAsset,
                            size: side,
                            borderRadius: coverRadius,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  const _InlineErrorBanner({
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spacingSm,
        vertical: AppDimensions.spacingXs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppDimensions.borderRadiusMd,
        border: Border.all(color: AppColors.error.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: AppDimensions.iconSm,
            color: AppColors.error,
          ),
          const SizedBox(width: AppDimensions.spacingXs),
          Expanded(
            child: Text(
              message,
              style: context.textTheme.bodySmall?.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            tooltip: 'Hatayı kapat',
            icon: const Icon(Icons.close_rounded, size: AppDimensions.iconXs),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _EmptyNowPlaying extends StatelessWidget {
  const _EmptyNowPlaying({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.spacingXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.music_off_rounded,
              size: AppDimensions.iconXl,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: AppDimensions.spacingMd),
            Text(
              'Aktif şarkı yok',
              style: context.textTheme.titleLarge,
            ),
            const SizedBox(height: AppDimensions.spacingXs),
            Text(
              'Dinlemeye başlamak için kütüphaneden bir MP3 seçin.',
              style: context.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppDimensions.spacingLg),
            OutlinedButton(
              onPressed: onClose,
              child: const Text('Kütüphaneye Dön'),
            ),
          ],
        ),
      ),
    );
  }
}
