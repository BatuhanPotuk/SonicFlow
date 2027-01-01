import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/duration_extensions.dart';

/// 1:1 finger-tracking playback seek bar with expanding translucent halo,
/// floating `mm:ss` live scrub preview, tabular timestamps, and subtle haptics.
///
/// While dragging, incoming position ticks are ignored so the thumb never
/// jitters or fights the finger; the target position commits on release.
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
  static const double _pillWidth = 58.0;
  static const double _pillHeight = 26.0;
  static const double _horizontalTrackInset = 18.0;

  double? _dragFraction;
  bool _hitStartBoundary = false;
  bool _hitEndBoundary = false;

  void _handleStart(double value) {
    HapticFeedback.selectionClick();
    _hitStartBoundary = value <= 0.005;
    _hitEndBoundary = value >= 0.995;
    setState(() => _dragFraction = value);
  }

  void _handleUpdate(double value) {
    if (value <= 0.005 && !_hitStartBoundary) {
      _hitStartBoundary = true;
      HapticFeedback.selectionClick();
    } else if (value > 0.02) {
      _hitStartBoundary = false;
    }

    if (value >= 0.995 && !_hitEndBoundary) {
      _hitEndBoundary = true;
      HapticFeedback.selectionClick();
    } else if (value < 0.98) {
      _hitEndBoundary = false;
    }

    setState(() => _dragFraction = value);
  }

  void _handleEnd(double value, int totalMs) {
    final target = Duration(milliseconds: (value * totalMs).round());
    setState(() => _dragFraction = null);
    widget.onSeek(target);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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
        LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            final usableWidth =
                (maxWidth - _horizontalTrackInset * 2).clamp(1.0, maxWidth);
            final thumbCenterX =
                _horizontalTrackInset + usableWidth * activeFraction;
            final pillLeft = (thumbCenterX - _pillWidth / 2)
                .clamp(0.0, (maxWidth - _pillWidth).clamp(0.0, maxWidth));

            return Stack(
              clipBehavior: Clip.none,
              children: [
                SliderTheme(
                  data: Theme.of(context).sliderTheme.copyWith(
                        activeTrackColor: AppColors.primary,
                        inactiveTrackColor: AppColors.border,
                        thumbColor: isDragging
                            ? AppColors.primaryLight
                            : AppColors.primary,
                        trackHeight: isDragging
                            ? 6.0
                            : AppDimensions.sliderTrackHeight,
                        overlayColor: AppColors.seekHalo,
                        overlayShape: RoundSliderOverlayShape(
                          overlayRadius: isDragging ? 22.0 : 14.0,
                        ),
                        thumbShape: RoundSliderThumbShape(
                          enabledThumbRadius: isDragging
                              ? AppDimensions.sliderThumbRadius + 2.0
                              : AppDimensions.sliderThumbRadius,
                          elevation: 0,
                          pressedElevation: 0,
                        ),
                      ),
                  child: Slider(
                    value: activeFraction,
                    onChangeStart: canSeek ? _handleStart : null,
                    onChanged: canSeek ? _handleUpdate : null,
                    onChangeEnd:
                        canSeek ? (value) => _handleEnd(value, totalMs) : null,
                  ),
                ),
                // Floating time preview pill rendered in overlay space with
                // zero layout shift when appearing/disappearing.
                Positioned(
                  left: pillLeft,
                  top: -(_pillHeight + 2),
                  child: IgnorePointer(
                    child: AnimatedSwitcher(
                      duration:
                          reduceMotion ? Duration.zero : AppMotion.seekHalo,
                      switchInCurve: AppMotion.easeOut,
                      switchOutCurve: AppMotion.easeOut,
                      transitionBuilder: (child, animation) {
                        if (reduceMotion) return child;
                        final scale = Tween<double>(begin: 0.92, end: 1.0)
                            .animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(scale: scale, child: child),
                        );
                      },
                      child: isDragging
                          ? Container(
                              key: const ValueKey('seek-preview-pill'),
                              width: _pillWidth,
                              height: _pillHeight,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: AppDimensions.borderRadiusFull,
                                border: Border.all(
                                  color: AppColors.primary
                                      .withValues(alpha: 0.55),
                                  width: 1.0,
                                ),
                              ),
                              child: Text(
                                displayedPosition.toElapsedClock,
                                style: AppTextStyles.duration.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                                maxLines: 1,
                              ),
                            )
                          : const SizedBox.shrink(
                              key: ValueKey('seek-preview-empty'),
                            ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.spacingXs,
          ),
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
