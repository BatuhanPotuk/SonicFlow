import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/extensions/context_extensions.dart';

/// One drawer row: AIMP-style left accent bar + icon + label.
/// The selected row is tinted electric blue; changes animate softly.
class DrawerMenuItem extends StatelessWidget {
  const DrawerMenuItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selectedIcon,
    this.selected = false,
    this.badge,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final bool selected;
  final String? badge;
  final VoidCallback onTap;

  static const Duration _duration = Duration(milliseconds: 180);

  @override
  Widget build(BuildContext context) {
    final foreground =
        selected ? AppColors.primaryLight : AppColors.textPrimary;
    final iconColor = selected ? AppColors.primary : AppColors.textSecondary;
    final badgeLabel = badge;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spacingSm,
        vertical: 2,
      ),
      child: Semantics(
        selected: selected,
        child: AnimatedContainer(
          duration: _duration,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryContainer : Colors.transparent,
            borderRadius: AppDimensions.borderRadiusSm,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: AppDimensions.borderRadiusSm,
              child: SizedBox(
                height: AppDimensions.drawerItemHeight,
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: _duration,
                      curve: Curves.easeOut,
                      width: selected
                          ? AppDimensions.drawerActiveIndicatorWidth
                          : 0,
                      height: AppDimensions.drawerIndicatorHeight,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: AppDimensions.borderRadiusFull,
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spacingSm),
                    Icon(
                      selected ? (selectedIcon ?? icon) : icon,
                      size: AppDimensions.iconSm,
                      color: iconColor,
                    ),
                    const SizedBox(width: AppDimensions.spacingMd),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.labelLarge?.copyWith(
                          color: foreground,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (badgeLabel != null) _Badge(label: badgeLabel),
                    const SizedBox(width: AppDimensions.spacingSm),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spacingXs,
        vertical: 3,
      ),
      decoration: const BoxDecoration(
        color: AppColors.secondaryContainer,
        borderRadius: AppDimensions.borderRadiusFull,
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: AppColors.secondary,
        ),
      ),
    );
  }
}
