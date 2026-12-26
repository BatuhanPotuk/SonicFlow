import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/pressable_scale.dart';

/// Primary transport controls for Now Playing: Stop, Previous, Play/Pause, Next.
///
/// Every button guarantees >= 48dp touch area and crisp press feedback while
/// keeping Play/Pause symmetrically centered.
class PlaybackControls extends StatelessWidget {
  const PlaybackControls({
    super.key,
    required this.isPlaying,
    required this.isLoading,
    required this.canSkipPrevious,
    required this.canSkipNext,
    required this.canStop,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
    required this.onStop,
  });

  final bool isPlaying;
  final bool isLoading;
  final bool canSkipPrevious;
  final bool canSkipNext;
  final bool canStop;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onStop;

  static const double _primaryButtonSize = 68.0;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        PressableScale(
          enabled: canStop,
          child: IconButton(
            onPressed: canStop
                ? () {
                    HapticFeedback.selectionClick();
                    onStop();
                  }
                : null,
            tooltip: 'Durdur',
            icon: const Icon(Icons.stop_rounded),
            iconSize: AppDimensions.iconMd,
            color: AppColors.textSecondary,
            disabledColor: AppColors.textMuted.withValues(alpha: 0.45),
          ),
        ),
        PressableScale(
          enabled: canSkipPrevious,
          child: IconButton(
            onPressed: canSkipPrevious
                ? () {
                    HapticFeedback.selectionClick();
                    onPrevious();
                  }
                : null,
            tooltip: 'Önceki şarkı',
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
                    child: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      key: ValueKey(isPlaying),
                      size: 36,
                    ),
                  ),
          ),
        ),
        PressableScale(
          enabled: canSkipNext,
          child: IconButton(
            onPressed: canSkipNext
                ? () {
                    HapticFeedback.selectionClick();
                    onNext();
                  }
                : null,
            tooltip: 'Sonraki şarkı',
            icon: const Icon(Icons.skip_next_rounded),
            iconSize: 34,
            color: AppColors.textPrimary,
            disabledColor: AppColors.textMuted.withValues(alpha: 0.45),
          ),
        ),
        // Symmetrical spacer balancing the Stop button so Play/Pause sits centered.
        const SizedBox(width: AppDimensions.minTouchTarget),
      ],
    );
  }
}
