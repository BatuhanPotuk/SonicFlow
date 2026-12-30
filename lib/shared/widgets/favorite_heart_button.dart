import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/theme.dart';

/// Accessible, haptic-enabled favorite heart toggle button used consistently
/// across song rows, Mini Player, Now Playing, Playlist Detail, and Favorites.
///
/// Uses a restrained one-shot scale pop when transitioning into the favorited
/// state and respects Android's Reduce Motion (`MediaQuery.disableAnimationsOf`).
class FavoriteHeartButton extends StatefulWidget {
  const FavoriteHeartButton({
    super.key,
    required this.isFavorite,
    required this.onPressed,
    this.iconSize = AppDimensions.iconSm,
    this.compact = false,
  });

  final bool isFavorite;
  final VoidCallback? onPressed;
  final double iconSize;

  /// Slightly trims horizontal footprint (`40dp` wide × `48dp` tall) for dense
  /// rows and narrow 320px Mini Player widths while preserving 48dp hit height.
  final bool compact;

  @override
  State<FavoriteHeartButton> createState() => _FavoriteHeartButtonState();
}

class _FavoriteHeartButtonState extends State<FavoriteHeartButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _popController;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.22)
            .chain(CurveTween(curve: AppMotion.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.22, end: 1.0)
            .chain(CurveTween(curve: AppMotion.easeOut)),
        weight: 55,
      ),
    ]).animate(_popController);
  }

  @override
  void didUpdateWidget(covariant FavoriteHeartButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isFavorite && widget.isFavorite) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (!reduceMotion) {
        _popController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _popController.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.onPressed == null) return;
    HapticFeedback.lightImpact();
    widget.onPressed!();
  }

  @override
  Widget build(BuildContext context) {
    final label =
        widget.isFavorite ? 'Favorilerden çıkar' : 'Favorilere ekle';

    return IconButton(
      onPressed: widget.onPressed != null ? _handleTap : null,
      tooltip: label,
      padding: widget.compact ? EdgeInsets.zero : null,
      constraints: widget.compact
          ? const BoxConstraints(
              minWidth: 38,
              minHeight: AppDimensions.minTouchTarget,
            )
          : const BoxConstraints(
              minWidth: AppDimensions.minTouchTarget,
              minHeight: AppDimensions.minTouchTarget,
            ),
      visualDensity:
          widget.compact ? VisualDensity.compact : VisualDensity.standard,
      icon: ScaleTransition(
        scale: _scale,
        child: Icon(
          widget.isFavorite
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          size: widget.iconSize,
          color:
              widget.isFavorite ? AppColors.primary : AppColors.textSecondary,
        ),
      ),
    );
  }
}
