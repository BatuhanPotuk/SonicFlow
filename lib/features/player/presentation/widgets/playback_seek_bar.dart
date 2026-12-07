import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/duration_extensions.dart';

/// 1:1 finger-tracking playback seek bar with tabular elapsed/total timestamps.
///
/// While the user drags the thumb, incoming position ticks are ignored so the
/// thumb never jitters or fights the finger; the target position commits on release.
class PlaybackSeekBar extends StatefulWidget {
  const PlaybackSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.enabled = true,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final bool enabled;

  @override
  State<PlaybackSeekBar> createState() => _PlaybackSeekBarState();
}

class _PlaybackSeekBarState extends State<PlaybackSeekBar> {
  double? _dragFraction;

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds;
    final canSeek = widget.enabled && totalMs > 0;

    final liveFraction = totalMs > 0
        ? (widget.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final activeFraction = _dragFraction ?? liveFraction;

    final displayedPosition = _dragFraction != null && totalMs > 0
        ? Duration(milliseconds: (_dragFraction! * totalMs).round())
        : widget.position;

    final totalLabel = totalMs > 0 ? widget.duration.toElapsedClock : '--:--';
    final isDragging = _dragFraction != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SliderTheme(
          data: Theme.of(context).sliderTheme.copyWith(
                trackHeight: isDragging ? 5.0 : AppDimensions.sliderTrackHeight,
                thumbShape: RoundSliderThumbShape(
                  enabledThumbRadius: isDragging
                      ? AppDimensions.sliderThumbRadius + 1.5
                      : AppDimensions.sliderThumbRadius,
                ),
              ),
          child: Slider(
            value: activeFraction,
            onChangeStart: canSeek
                ? (value) => setState(() => _dragFraction = value)
                : null,
            onChanged: canSeek
                ? (value) => setState(() => _dragFraction = value)
                : null,
            onChangeEnd: canSeek
                ? (value) {
                    final target = Duration(
                      milliseconds: (value * totalMs).round(),
                    );
                    setState(() => _dragFraction = null);
                    widget.onSeek(target);
                  }
                : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spacingXs),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                displayedPosition.toElapsedClock,
                style: AppTextStyles.duration.copyWith(
                  color: isDragging
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
              Text(
                totalLabel,
                style: AppTextStyles.duration.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
