import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// SonicFlow brand mark: an equalizer glyph on an electric-blue tinted tile.
class SonicFlowLogo extends StatelessWidget {
  const SonicFlowLogo({super.key, this.size = AppDimensions.logoSizeMd});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.primaryContainer,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.4),
            width: AppDimensions.borderWidth,
          ),
        ),
        child: Icon(
          Icons.graphic_eq_rounded,
          size: size * 0.58,
          color: AppColors.primaryLight,
        ),
      ),
    );
  }
}
