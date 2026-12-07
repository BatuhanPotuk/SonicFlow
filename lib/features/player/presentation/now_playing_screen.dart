import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/utils/file_name_formatter.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/album_artwork.dart';
import '../../library/domain/song.dart';
import 'player_controller.dart';
import 'widgets/mini_player.dart';
import 'widgets/playback_controls.dart';
import 'widgets/playback_seek_bar.dart';

/// Full-screen Now Playing view synchronized with the single [PlayerController].
///
/// Supports 1:1 vertical drag-to-dismiss with interruptible snap-back,
/// jitter-free seek scrubbing, subtle playing/paused cover scale feedback,
/// and overflow-safe layout across compact and large Android screens.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({
    super.key,
    required this.controller,
  });

  final PlayerController controller;

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen>
    with SingleTickerProviderStateMixin {
  static const double _dismissDistanceThreshold = 120.0;
  static const double _dismissVelocityThreshold = 550.0;

  final ValueNotifier<double> _dragOffsetY = ValueNotifier<double>(0.0);
  late final AnimationController _snapController;
  Animation<double>? _snapAnimation;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: AppMotion.snapBack,
    )..addListener(() {
        final anim = _snapAnimation;
        if (anim != null) {
          _dragOffsetY.value = anim.value;
        }
      });
  }

  @override
  void dispose() {
    _snapController.dispose();
    _dragOffsetY.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details) {
    // Interruptible: stop any in-flight snap-back and track from live offset.
    if (_snapController.isAnimating) {
      _snapController.stop();
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    final next = _dragOffsetY.value + delta;
    // 1:1 downward tracking; gentle rubber-band resistance upward past 0.
    if (next < 0) {
      _dragOffsetY.value = next * 0.16;
    } else {
      _dragOffsetY.value = next;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dragOffsetY.value > _dismissDistanceThreshold ||
        velocity > _dismissVelocityThreshold) {
      Navigator.of(context).maybePop();
      return;
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _dragOffsetY.value = 0.0;
      return;
    }

    _snapAnimation = Tween<double>(
      begin: _dragOffsetY.value,
      end: 0.0,
    ).animate(
      CurvedAnimation(parent: _snapController, curve: AppMotion.easeOut),
    );
    _snapController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final state = widget.controller.state;
        final song = state.currentSong;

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
            onVerticalDragStart: _onDragStart,
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            child: Scaffold(
              backgroundColor: AppColors.background,
              body: SafeArea(
                child: Column(
                  children: [
                    _NowPlayingTopBar(
                      onClose: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: song == null
                          ? _EmptyNowPlaying(
                              onClose: () => Navigator.of(context).maybePop(),
                            )
                          : _NowPlayingBody(
                              song: song,
                              controller: widget.controller,
                              reduceMotion: reduceMotion,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NowPlayingTopBar extends StatelessWidget {
  const _NowPlayingTopBar({required this.onClose});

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
    required this.controller,
    required this.reduceMotion,
  });

  final Song song;
  final PlayerController controller;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final textTheme = context.textTheme;
    final showAlbum = song.album.trim().isNotEmpty &&
        song.album != FileNameFormatter.unknownAlbum;
    final canStop = state.isPlaying || state.position > Duration.zero;
    final canSkipPrev = state.hasPrevious || state.position > Duration.zero;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxArtworkSide = math.min(
          AppDimensions.nowPlayingArtworkMaxWidth,
          math.min(
            constraints.maxWidth - AppDimensions.spacingXxl,
            constraints.maxHeight * 0.44,
          ),
        ).clamp(140.0, AppDimensions.nowPlayingArtworkMaxWidth);

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.spacingXl,
            AppDimensions.spacingSm,
            AppDimensions.spacingXl,
            AppDimensions.spacingXl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: maxArtworkSide,
                    height: maxArtworkSide,
                    child: AnimatedScale(
                      scale:
                          (state.isPlaying || reduceMotion) ? 1.0 : 0.94,
                      duration: reduceMotion
                          ? Duration.zero
                          : AppMotion.artworkScale,
                      curve: AppMotion.easeOut,
                      child: Hero(
                        tag: MiniPlayer.heroTagFor(song),
                        child: AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : AppMotion.stateChange,
                          child: AlbumArtwork(
                            key: ValueKey(song.id),
                            colorIndex: song.artworkIndex,
                            filePath: song.coverPath,
                            assetPath: song.coverAsset,
                            size: maxArtworkSide,
                            borderRadius: AppDimensions.borderRadiusLg,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppDimensions.spacingXl),
                  AnimatedSwitcher(
                    duration: reduceMotion
                        ? Duration.zero
                        : AppMotion.stateChange,
                    child: Column(
                      key: ValueKey(song.id),
                      children: [
                        Text(
                          song.title,
                          style: textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          song.artist,
                          style: textTheme.bodyLarge?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (showAlbum) ...[
                          const SizedBox(height: 4),
                          Text(
                            song.album,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: AppDimensions.spacingMd),
                    _InlineErrorBanner(
                      message: state.errorMessage!,
                      onDismiss: controller.clearError,
                    ),
                  ],
                  const SizedBox(height: AppDimensions.spacingXl),
                  PlaybackSeekBar(
                    position: state.position,
                    duration: state.effectiveDuration,
                    enabled: !state.isLoading,
                    onSeek: controller.seek,
                  ),
                  const SizedBox(height: AppDimensions.spacingLg),
                  PlaybackControls(
                    isPlaying: state.isPlaying,
                    isLoading: state.isLoading,
                    canSkipPrevious: canSkipPrev,
                    canSkipNext: state.hasNext,
                    canStop: canStop,
                    onPrevious: controller.skipToPrevious,
                    onPlayPause: controller.togglePlayPause,
                    onNext: controller.skipToNext,
                    onStop: controller.stop,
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
