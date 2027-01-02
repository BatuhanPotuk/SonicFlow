import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../domain/equalizer_models.dart';

/// Vertical single-band graphic equalizer fader engineered for 1:1 finger
/// tracking without fighting parent page scroll.
///
/// - Uses [ValueNotifier] + [RepaintBoundary] so dragging repaints only this
///   band cell at 60/120 FPS without rebuilding the rest of the screen.
/// - Smoothly animates (`220ms`, [AppMotion.easeOut]) when values change
///   programmatically (preset switch / reset), honoring Reduce Motion.
/// - Uses fixed-width tabular dB labels for zero layout shift.
/// - Exposes full `Semantics` slider metadata (band frequency, dB value,
///   increment/decrement actions).
class VerticalEqBandSlider extends StatefulWidget {
  const VerticalEqBandSlider({
    super.key,
    required this.band,
    required this.minDecibels,
    required this.maxDecibels,
    required this.enabled,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final EqualizerBand band;
  final double minDecibels;
  final double maxDecibels;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  State<VerticalEqBandSlider> createState() => _VerticalEqBandSliderState();
}

class _VerticalEqBandSliderState extends State<VerticalEqBandSlider>
    with SingleTickerProviderStateMixin {
  static const double _trackHeight = 128.0;
  static const double _verticalPadding = 12.0;

  late final ValueNotifier<double> _displayGain;
  late final AnimationController _glideController;
  Animation<double>? _glideAnimation;
  bool _isDragging = false;
  bool _crossedZero = false;

  @override
  void initState() {
    super.initState();
    _displayGain = ValueNotifier<double>(widget.band.gainDb);
    _glideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        final anim = _glideAnimation;
        if (anim != null && !_isDragging) {
          _displayGain.value = anim.value;
        }
      });
  }

  @override
  void didUpdateWidget(covariant VerticalEqBandSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isDragging) return;
    if ((widget.band.gainDb - _displayGain.value).abs() < 0.01) return;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _glideController.stop();
      _displayGain.value = widget.band.gainDb;
      return;
    }

    _glideAnimation = Tween<double>(
      begin: _displayGain.value,
      end: widget.band.gainDb,
    ).animate(
      CurvedAnimation(parent: _glideController, curve: AppMotion.easeOut),
    );
    _glideController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _glideController.dispose();
    _displayGain.dispose();
    super.dispose();
  }

  double _gainFromLocalDy(double dy, double boxHeight) {
    final usable = (boxHeight - _verticalPadding * 2).clamp(1.0, boxHeight);
    final fraction = (1.0 - ((dy - _verticalPadding) / usable)).clamp(0.0, 1.0);
    final raw = widget.minDecibels +
        fraction * (widget.maxDecibels - widget.minDecibels);
    return ((raw * 2).round() / 2.0).clamp(
      widget.minDecibels,
      widget.maxDecibels,
    );
  }

  void _updateFromDy(double dy, double boxHeight) {
    final prev = _displayGain.value;
    final next = _gainFromLocalDy(dy, boxHeight);
    if ((next - prev).abs() < 0.01) return;

    // Tactile center detent when crossing 0.0 dB.
    if (next.abs() < 0.05 && !_crossedZero) {
      _crossedZero = true;
      HapticFeedback.selectionClick();
    } else if (next.abs() >= 0.5) {
      _crossedZero = false;
    }

    _displayGain.value = next;
    widget.onChanged(next);
  }

  void _handleDragStart(DragStartDetails details, double boxHeight) {
    if (!widget.enabled) return;
    _glideController.stop();
    HapticFeedback.selectionClick();
    setState(() => _isDragging = true);
    _updateFromDy(details.localPosition.dy, boxHeight);
  }

  void _handleDragUpdate(DragUpdateDetails details, double boxHeight) {
    if (!widget.enabled) return;
    _updateFromDy(details.localPosition.dy, boxHeight);
  }

  void _handleDragEnd() {
    if (!_isDragging) return;
    setState(() => _isDragging = false);
    widget.onChangeEnd(_displayGain.value);
  }

  void _handleTapDown(TapDownDetails details, double boxHeight) {
    if (!widget.enabled) return;
    _glideController.stop();
    HapticFeedback.selectionClick();
    final next = _gainFromLocalDy(details.localPosition.dy, boxHeight);
    _displayGain.value = next;
    widget.onChanged(next);
    widget.onChangeEnd(next);
  }

  void _stepBy(double delta) {
    if (!widget.enabled) return;
    final next = ((_displayGain.value + delta) * 2).round() / 2.0;
    final clamped = next.clamp(widget.minDecibels, widget.maxDecibels);
    _displayGain.value = clamped;
    widget.onChanged(clamped);
    widget.onChangeEnd(clamped);
  }

  String _formatCompactDb(double gain) {
    final rounded = (gain * 10).round() / 10.0;
    if (rounded.abs() < 0.05) return '0';
    final sign = rounded > 0 ? '+' : '';
    if ((rounded - rounded.roundToDouble()).abs() < 0.05) {
      return '$sign${rounded.round()}';
    }
    return '$sign${rounded.toStringAsFixed(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final freqLabel = widget.band.frequencyLabel;

    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: _displayGain,
        builder: (context, gain, _) {
          final formattedDb = '${_formatCompactDb(gain)} dB';
          final increased = (gain + 1.0).clamp(
            widget.minDecibels,
            widget.maxDecibels,
          );
          final decreased = (gain - 1.0).clamp(
            widget.minDecibels,
            widget.maxDecibels,
          );
          final activeColor = widget.enabled
              ? (_isDragging ? AppColors.primaryLight : AppColors.primary)
              : AppColors.textMuted;

          return Semantics(
            slider: true,
            enabled: widget.enabled,
            label: '$freqLabel Hz bandı',
            value: formattedDb,
            increasedValue: '${_formatCompactDb(increased)} dB',
            decreasedValue: '${_formatCompactDb(decreased)} dB',
            onIncrease: widget.enabled ? () => _stepBy(1.0) : null,
            onDecrease: widget.enabled ? () => _stepBy(-1.0) : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Fixed-height tabular dB readout (zero layout shift).
                SizedBox(
                  height: 18,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      formattedDb,
                      style: AppTextStyles.duration.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: widget.enabled
                            ? (gain.abs() >= 0.05 || _isDragging
                                ? AppColors.primaryLight
                                : AppColors.textSecondary)
                            : AppColors.textMuted,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // Vertical fader card capturing vertical drag cleanly.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: widget.enabled
                      ? (d) => _handleTapDown(d, _trackHeight)
                      : null,
                  onVerticalDragStart: widget.enabled
                      ? (d) => _handleDragStart(d, _trackHeight)
                      : null,
                  onVerticalDragUpdate: widget.enabled
                      ? (d) => _handleDragUpdate(d, _trackHeight)
                      : null,
                  onVerticalDragEnd: widget.enabled ? (_) => _handleDragEnd() : null,
                  onVerticalDragCancel: widget.enabled ? _handleDragEnd : null,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : AppMotion.pressFeedback,
                    curve: AppMotion.easeOut,
                    height: _trackHeight,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppDimensions.borderRadiusMd,
                      border: Border.all(
                        color: _isDragging
                            ? AppColors.primary.withValues(alpha: 0.7)
                            : AppColors.border,
                        width: _isDragging
                            ? AppDimensions.borderWidthFocused
                            : AppDimensions.borderWidth,
                      ),
                    ),
                    child: CustomPaint(
                      painter: _VerticalFaderPainter(
                        gain: gain,
                        minDecibels: widget.minDecibels,
                        maxDecibels: widget.maxDecibels,
                        activeColor: activeColor,
                        inactiveTrackColor: AppColors.border,
                        zeroTickColor: AppColors.textMuted.withValues(alpha: 0.4),
                        isDragging: _isDragging,
                        verticalPadding: _verticalPadding,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 16,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      freqLabel,
                      style: AppTextStyles.duration.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: widget.enabled
                            ? AppColors.textSecondary
                            : AppColors.textMuted,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _VerticalFaderPainter extends CustomPainter {
  const _VerticalFaderPainter({
    required this.gain,
    required this.minDecibels,
    required this.maxDecibels,
    required this.activeColor,
    required this.inactiveTrackColor,
    required this.zeroTickColor,
    required this.isDragging,
    required this.verticalPadding,
  });

  final double gain;
  final double minDecibels;
  final double maxDecibels;
  final Color activeColor;
  final Color inactiveTrackColor;
  final Color zeroTickColor;
  final bool isDragging;
  final double verticalPadding;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final topY = verticalPadding;
    final bottomY = size.height - verticalPadding;
    final spanY = (bottomY - topY).clamp(1.0, size.height);
    final dbRange = (maxDecibels - minDecibels).abs();
    final norm = dbRange <= 0
        ? 0.5
        : ((gain - minDecibels) / dbRange).clamp(0.0, 1.0);
    final zeroNorm = dbRange <= 0
        ? 0.5
        : ((0.0 - minDecibels) / dbRange).clamp(0.0, 1.0);

    final thumbY = bottomY - norm * spanY;
    final zeroY = bottomY - zeroNorm * spanY;

    // 1. Subtle horizontal 0 dB reference tick.
    final tickPaint = Paint()
      ..color = zeroTickColor
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(centerX - 11, zeroY),
      Offset(centerX + 11, zeroY),
      tickPaint,
    );

    // 2. Inactive vertical rail.
    final railPaint = Paint()
      ..color = inactiveTrackColor
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(centerX, topY),
      Offset(centerX, bottomY),
      railPaint,
    );

    // 3. Active Electric Blue fill from 0 dB reference to current thumb position.
    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(centerX, zeroY),
      Offset(centerX, thumbY),
      activePaint,
    );

    // 4. Translucent touch halo when actively dragging.
    if (isDragging) {
      final haloPaint = Paint()..color = AppColors.seekHalo;
      canvas.drawCircle(Offset(centerX, thumbY), 16.0, haloPaint);
    }

    // 5. Crisp Poweramp-inspired pill fader thumb.
    final thumbRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(centerX, thumbY),
        width: isDragging ? 22.0 : 18.0,
        height: isDragging ? 10.0 : 8.5,
      ),
      const Radius.circular(5.0),
    );
    final thumbPaint = Paint()..color = activeColor;
    canvas.drawRRect(thumbRect, thumbPaint);
  }

  @override
  bool shouldRepaint(covariant _VerticalFaderPainter oldDelegate) {
    return oldDelegate.gain != gain ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.isDragging != isDragging ||
        oldDelegate.minDecibels != minDecibels ||
        oldDelegate.maxDecibels != maxDecibels;
  }
}
