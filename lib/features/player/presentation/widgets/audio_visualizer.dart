import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

/// Lightweight audio visualizer isolated in a single [RepaintBoundary] and
/// painted via [CustomPainter] repaint listenables (zero widget rebuilds/frame).
///
/// CPU & battery guarantees:
/// - Smoothly lowers bars to resting height on pause, then stops its phase
///   controller so zero frames tick while paused.
/// - Implements [WidgetsBindingObserver] to halt ticking in background states.
/// - Renders calm static bars under Android Reduce Motion.
class AudioVisualizer extends StatefulWidget {
  const AudioVisualizer.waveform({
    super.key,
    required this.isPlaying,
    this.progress = 0.0,
    this.height = 24.0,
    this.barCount = 28,
  })  : _mini = false,
        width = null;

  const AudioVisualizer.mini({
    super.key,
    required this.isPlaying,
    this.height = 14.0,
    this.width = 14.0,
  })  : _mini = true,
        progress = 1.0,
        barCount = 3;

  final bool isPlaying;
  final double progress;
  final double height;
  final double? width;
  final int barCount;
  final bool _mini;

  @override
  State<AudioVisualizer> createState() => _AudioVisualizerState();
}

class _AudioVisualizerState extends State<AudioVisualizer>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _phaseController;
  late final AnimationController _amplitudeController;
  late final Listenable _repaintListenable;
  bool _isForeground = true;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _phaseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _amplitudeController = AnimationController(
      vsync: this,
      duration: AppMotion.stateChange,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            _phaseController.isAnimating) {
          _phaseController.stop(canceled: false);
        }
      });
    _repaintListenable = Listenable.merge([
      _phaseController,
      _amplitudeController,
    ]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncState();
  }

  @override
  void didUpdateWidget(covariant AudioVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncState();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextForeground = state == AppLifecycleState.resumed;
    if (_isForeground != nextForeground) {
      _isForeground = nextForeground;
      _syncState();
    }
  }

  void _syncState() {
    if (_reduceMotion || !_isForeground) {
      _phaseController.stop(canceled: false);
      _amplitudeController.value = widget.isPlaying ? 0.55 : 0.0;
      return;
    }

    if (widget.isPlaying) {
      if (!_phaseController.isAnimating) {
        _phaseController.repeat();
      }
      _amplitudeController.forward();
    } else {
      _amplitudeController.reverse();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phaseController.dispose();
    _amplitudeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.width ?? double.infinity,
          height: widget.height,
          child: CustomPaint(
            painter: _VisualizerPainter(
              phase: _phaseController,
              amplitude: _amplitudeController,
              progress: widget.progress.clamp(0.0, 1.0),
              barCount: widget.barCount,
              mini: widget._mini,
              repaint: _repaintListenable,
            ),
          ),
        ),
      ),
    );
  }
}

class _VisualizerPainter extends CustomPainter {
  _VisualizerPainter({
    required this.phase,
    required this.amplitude,
    required this.progress,
    required this.barCount,
    required this.mini,
    required super.repaint,
  });

  final Animation<double> phase;
  final Animation<double> amplitude;
  final double progress;
  final int barCount;
  final bool mini;

  static const List<double> _miniPhases = [0.2, 1.9, 3.6];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || barCount <= 0) return;

    final t = phase.value * 2 * math.pi;
    final amp = amplitude.value;

    if (mini) {
      _paintMini(canvas, size, t, amp);
    } else {
      _paintWaveform(canvas, size, t, amp);
    }
  }

  void _paintMini(Canvas canvas, Size size, double t, double amp) {
    final gap = 2.0;
    final barWidth = (size.width - gap * (barCount - 1)) / barCount;
    final radius = Radius.circular(barWidth / 2);
    final paint = Paint()
      ..color = amp > 0.05 ? AppColors.secondary : AppColors.primaryLight
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final rest = i == 1 ? 0.42 : 0.26;
      final wave = 0.5 + 0.5 * math.sin(t * 2 + _miniPhases[i % _miniPhases.length]);
      final factor = (rest + amp * (0.18 + wave * 0.54)).clamp(0.22, 1.0);
      final barHeight = size.height * factor;
      final left = i * (barWidth + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height - barHeight, barWidth, barHeight),
        radius,
      );
      canvas.drawRRect(rect, paint);
    }
  }

  void _paintWaveform(Canvas canvas, Size size, double t, double amp) {
    final slotWidth = size.width / barCount;
    final barWidth = (slotWidth * 0.42).clamp(2.2, 3.6);
    final radius = Radius.circular(barWidth / 2);
    final centerY = size.height / 2;

    final playedPaint = Paint()..style = PaintingStyle.fill;
    final unplayedPaint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final norm = barCount == 1 ? 0.5 : i / (barCount - 1);
      // Gentle center envelope so edges stay calm and music-focused.
      final envelope = 0.45 + 0.55 * math.sin(norm * math.pi);
      final harmonic = 0.5 +
          0.32 * math.sin(t + i * 0.72) +
          0.18 * math.cos(t * 2 - i * 1.15);
      final restHeight = 0.18 + 0.14 * envelope;
      final activeHeight =
          restHeight + amp * envelope * harmonic.clamp(0.0, 1.0) * 0.72;
      final barHeight = (size.height * activeHeight.clamp(0.16, 1.0));

      final x = i * slotWidth + (slotWidth - barWidth) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, centerY - barHeight / 2, barWidth, barHeight),
        radius,
      );

      final isPlayed = norm <= progress;
      if (isPlayed) {
        playedPaint.color =
            Color.lerp(AppColors.primary, AppColors.secondary, norm * 0.65) ??
                AppColors.primary;
        canvas.drawRRect(rect, playedPaint);
      } else {
        canvas.drawRRect(rect, unplayedPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VisualizerPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.barCount != barCount ||
      oldDelegate.mini != mini;
}
