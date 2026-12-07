import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';

/// Lightweight press feedback: scales its child down slightly while a pointer
/// is down. Composite-only (transform) and respects reduced-motion settings.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.pressedScale = 0.97,
    this.enabled = true,
  });

  final Widget child;
  final double pressedScale;
  final bool enabled;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final activeScale =
        widget.enabled && !reduceMotion && _pressed ? widget.pressedScale : 1.0;

    return Listener(
      onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: activeScale,
        duration: reduceMotion ? Duration.zero : AppMotion.pressFeedback,
        curve: AppMotion.easeOut,
        child: widget.child,
      ),
    );
  }
}
