import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/pressable_scale.dart';
import '../../domain/playback_state.dart';

/// Primary 5-button transport row for Now Playing:
/// `Shuffle` — `Previous` — circular Electric Blue `Play/Pause` — `Next` — `Repeat`.
///
/// Every button guarantees a >= 48dp touch target, crisp `PressableScale`
/// feedback, subtle haptics, explicit `Semantics` state labels, active dot
/// indicators (so color is never the sole cue), and overflow safety down to
/// 320px/375px screen widths.
class PlaybackControls extends StatelessWidget {
  const PlaybackControls({
    super.key,
    required this.isPlaying,
    required this.isLoading,
    required this.canSkipPrevious,
    required this.canSkipNext,
    required this.isShuffleEnabled,
    required this.repeatMode,
    required this.onToggleShuffle,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
    required this.onCycleRepeat,
  });

  final bool isPlaying;
  final bool isLoading;
  final bool canSkipPrevious;
  final bool canSkipNext;
  final bool isShuffleEnabled;
  final PlaybackRepeatMode repeatMode;
  final VoidCallback onToggleShuffle;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onCycleRepeat;

  static const double _primaryButtonSize = 64.0;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isRepeatActive = repeatMode != PlaybackRepeatMode.off;

    final shuffleTooltip =
        isShuffleEnabled ? 'Karıştırma açık' : 'Karıştırma kapalı';
    final repeatTooltip = switch (repeatMode) {
      PlaybackRepeatMode.off => 'Tekrar kapalı',
      PlaybackRepeatMode.all => 'Tekrar: Tümü',
      PlaybackRepeatMode.one => 'Tekrar: Tek şarkı',
    };

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _ModeToggleButton(
          isActive: isShuffleEnabled,
          tooltip: shuffleTooltip,
          reduceMotion: reduceMotion,
          icon: Icon(
            Icons.shuffle_rounded,
            key: ValueKey('shuffle-$isShuffleEnabled'),
            size: 22,
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            onToggleShuffle();
          },
        ),
        PressableScale(
          enabled: canSkipPrevious,
          pressedScale: 0.94,
          child: IconButton(
            onPressed: canSkipPrevious
                ? () {
                    HapticFeedback.selectionClick();
                    onPrevious();
                  }
                : null,
            tooltip: 'Önceki şarkı',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: AppDimensions.minTouchTarget,
              minHeight: AppDimensions.minTouchTarget,
            ),
            icon: const Icon(Icons.skip_previous_rounded),
            iconSize: 34,
            color: AppColors.textPrimary,
            disabledColor: AppColors.textMuted.withValues(alpha: 0.45),
          ),
        ),
        PressableScale(
          enabled: !isLoading,
          pressedScale: 0.94,
          child: IconButton.filled(
            onPressed: isLoading
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    onPlayPause();
                  },
            tooltip: isPlaying ? 'Duraklat' : 'Oynat',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.primary,
              disabledBackgroundColor: AppColors.primaryContainer,
              foregroundColor: AppColors.onPrimary,
              fixedSize: const Size.square(_primaryButtonSize),
              minimumSize: const Size.square(_primaryButtonSize),
              padding: EdgeInsets.zero,
              shape: const CircleBorder(),
            ),
            icon: isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.onPrimary,
                    ),
                  )
                : AnimatedSwitcher(
                    duration:
                        reduceMotion ? Duration.zero : AppMotion.stateChange,
                    switchInCurve: AppMotion.easeOut,
                    switchOutCurve: AppMotion.easeOut,
                    transitionBuilder: (child, animation) {
                      if (reduceMotion) {
                        return FadeTransition(opacity: animation, child: child);
                      }
                      final scale =
                          Tween<double>(begin: 0.92, end: 1.0).animate(animation);
                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(scale: scale, child: child),
                      );
                    },
                    child: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      key: ValueKey(isPlaying),
                      size: 34,
                    ),
                  ),
          ),
        ),
        PressableScale(
          enabled: canSkipNext,
          pressedScale: 0.94,
          child: IconButton(
            onPressed: canSkipNext
                ? () {
                    HapticFeedback.selectionClick();
                    onNext();
                  }
                : null,
            tooltip: 'Sonraki şarkı',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: AppDimensions.minTouchTarget,
              minHeight: AppDimensions.minTouchTarget,
            ),
            icon: const Icon(Icons.skip_next_rounded),
            iconSize: 34,
            color: AppColors.textPrimary,
            disabledColor: AppColors.textMuted.withValues(alpha: 0.45),
          ),
        ),
        _ModeToggleButton(
          isActive: isRepeatActive,
          tooltip: repeatTooltip,
          reduceMotion: reduceMotion,
          icon: Icon(
            repeatMode == PlaybackRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            key: ValueKey('repeat-${repeatMode.name}'),
            size: 22,
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            onCycleRepeat();
          },
        ),
      ],
    );
  }
}

/// Secondary mode button (Shuffle / Repeat) with >= 48dp hit target,
/// GPU-only state transition, and a subtle active indicator dot beneath the icon.
class _ModeToggleButton extends StatelessWidget {
  const _ModeToggleButton({
    required this.isActive,
    required this.tooltip,
    required this.reduceMotion,
    required this.icon,
    required this.onPressed,
  });

  final bool isActive;
  final String tooltip;
  final bool reduceMotion;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion ? Duration.zero : AppMotion.stateChange;

    return Semantics(
      toggled: isActive,
      child: PressableScale(
        pressedScale: 0.94,
        child: IconButton(
          onPressed: onPressed,
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(
            minWidth: AppDimensions.minTouchTarget,
            minHeight: AppDimensions.minTouchTarget,
          ),
          color: isActive ? AppColors.primary : AppColors.textSecondary,
          icon: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: duration,
                switchInCurve: AppMotion.easeOut,
                switchOutCurve: AppMotion.easeOut,
                transitionBuilder: (child, animation) {
                  if (reduceMotion) {
                    return FadeTransition(opacity: animation, child: child);
                  }
                  final scale =
                      Tween<double>(begin: 0.92, end: 1.0).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(scale: scale, child: child),
                  );
                },
                child: icon,
              ),
              const SizedBox(height: 3),
              ExcludeSemantics(
                child: AnimatedOpacity(
                  opacity: isActive ? 1.0 : 0.0,
                  duration: duration,
                  curve: AppMotion.easeOut,
                  child: AnimatedScale(
                    scale: (isActive || reduceMotion) ? 1.0 : 0.9,
                    duration: duration,
                    curve: AppMotion.easeOut,
                    child: const SizedBox(
                      width: 4,
                      height: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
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
