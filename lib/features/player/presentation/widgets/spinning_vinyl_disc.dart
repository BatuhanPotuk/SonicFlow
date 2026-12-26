import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/album_artwork.dart';

/// Matte-black vinyl disc with concentric grooves and centered circular album
/// artwork that rotates calmly while playing.
///
/// Performance & lifecycle guarantees:
/// - Isolated in a [RepaintBoundary] and driven by [RotationTransition]
///   (compositor transform only; zero child rebuilds per frame).
/// - Pauses at its current rotation angle without jumping back to 0° and
///   resumes from that exact angle.
/// - Implements [WidgetsBindingObserver] to stop ticking whenever the app
///   enters background/inactive states.
/// - Respects Android Reduce Motion (`MediaQuery.disableAnimationsOf`).
class SpinningVinylDisc extends StatefulWidget {
  const SpinningVinylDisc({
    super.key,
    required this.size,
    required this.isPlaying,
    required this.colorIndex,
    this.filePath,
    this.assetPath,
    this.compact = false,
  });

  final double size;
  final bool isPlaying;
  final int colorIndex;
  final String? filePath;
  final String? assetPath;

  /// True for the 44dp Mini Player disc (enlarges center label for legibility).
  final bool compact;

  @override
  State<SpinningVinylDisc> createState() => _SpinningVinylDiscState();
}

class _SpinningVinylDiscState extends State<SpinningVinylDisc>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _isForeground = true;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.vinylRotation,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncSpinState();
  }

  @override
  void didUpdateWidget(covariant SpinningVinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncSpinState();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextForeground = state == AppLifecycleState.resumed;
    if (_isForeground != nextForeground) {
      _isForeground = nextForeground;
      _syncSpinState();
    }
  }

  void _syncSpinState() {
    final shouldSpin = widget.isPlaying && _isForeground && !_reduceMotion;
    if (shouldSpin) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        // Keep current turn angle; never snap back to 0.
        _controller.stop(canceled: false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labelRatio = widget.compact ? 0.62 : 0.48;
    final labelSize = widget.size * labelRatio;
    final spindleSize = widget.compact ? 5.0 : 12.0;

    return RepaintBoundary(
      child: RotationTransition(
        turns: _controller,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(widget.size),
                painter: _VinylGroovesPainter(compact: widget.compact),
              ),
              AlbumArtwork(
                colorIndex: widget.colorIndex,
                filePath: widget.filePath,
                assetPath: widget.assetPath,
                size: labelSize,
                borderRadius: AppDimensions.borderRadiusFull,
                borderColor: AppColors.vinylGroove,
                borderWidth: 1.0,
              ),
              Container(
                width: spindleSize,
                height: spindleSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.background,
                  border: Border.all(
                    color: AppColors.border,
                    width: widget.compact ? 0.8 : 1.5,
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

class _VinylGroovesPainter extends CustomPainter {
  const _VinylGroovesPainter({required this.compact});

  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;

    // Matte black vinyl base.
    final basePaint = Paint()
      ..color = AppColors.vinylSurface
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, basePaint);

    // Subtle angular sheen so rotation reads clearly without harsh glare.
    final sheenPaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Colors.transparent,
          AppColors.vinylSheen,
          Colors.transparent,
          AppColors.vinylSheen,
          Colors.transparent,
        ],
        stops: [0.0, 0.18, 0.38, 0.68, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, sheenPaint);

    // Concentric fine grooves.
    final groovePaint = Paint()
      ..color = AppColors.vinylGroove
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 0.65 : 0.9;

    final ringFactors = compact
        ? const [0.76, 0.88]
        : const [0.58, 0.66, 0.74, 0.82, 0.90];
    for (final factor in ringFactors) {
      canvas.drawCircle(center, radius * factor, groovePaint);
    }

    // Crisp outer rim hairline so vinyl separates from #101116 background.
    final rimPaint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radius - 0.5, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _VinylGroovesPainter oldDelegate) =>
      oldDelegate.compact != compact;
}

/// Minimal matte tonearm overlay shown on the Full Player vinyl mode.
///
/// Pivots smoothly onto the record while playing and retracts when paused.
class VinylTonearm extends StatelessWidget {
  const VinylTonearm({
    super.key,
    required this.isPlaying,
    required this.discSize,
  });

  final bool isPlaying;
  final double discSize;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final armHeight = discSize * 0.54;
    final armWidth = math.max(26.0, discSize * 0.13);

    return ExcludeSemantics(
      child: IgnorePointer(
        child: AnimatedRotation(
          turns: isPlaying ? 0.045 : -0.025,
          alignment: const Alignment(0.15, -0.78),
          duration: reduceMotion ? Duration.zero : AppMotion.tonearmMove,
          curve: AppMotion.easeOut,
          child: SizedBox(
            width: armWidth,
            height: armHeight,
            child: CustomPaint(
              painter: _TonearmPainter(isPlaying: isPlaying),
            ),
          ),
        ),
      ),
    );
  }
}

class _TonearmPainter extends CustomPainter {
  const _TonearmPainter({required this.isPlaying});

  final bool isPlaying;

  @override
  void paint(Canvas canvas, Size size) {
    final pivot = Offset(size.width * 0.58, size.height * 0.11);
    final elbow = Offset(size.width * 0.55, size.height * 0.72);
    final tip = Offset(size.width * 0.28, size.height * 0.91);

    // Arm shaft.
    final shaftPaint = Paint()
      ..color = AppColors.vinylTonearm
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(pivot.dx, pivot.dy)
      ..lineTo(elbow.dx, elbow.dy)
      ..lineTo(tip.dx, tip.dy);
    canvas.drawPath(path, shaftPaint);

    // Pivot housing.
    final pivotBase = Paint()..color = AppColors.surfaceElevated;
    final pivotRing = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(pivot, 11, pivotBase);
    canvas.drawCircle(pivot, 11, pivotRing);
    canvas.drawCircle(
      pivot,
      4,
      Paint()
        ..color = isPlaying ? AppColors.primary : AppColors.textMuted,
    );

    // Cartridge head.
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(0.62);
    final headRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-4.5, -3.0, 9.0, 14.0),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(headRect, Paint()..color = AppColors.vinylTonearmHead);
    canvas.drawRRect(
      headRect,
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TonearmPainter oldDelegate) =>
      oldDelegate.isPlaying != isPlaying;
}
