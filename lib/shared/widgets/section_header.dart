import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../extensions/context_extensions.dart';

/// Section title with optional muted count subtitle and trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.topSpacing = AppDimensions.spacingMd,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double topSpacing;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    final sub = subtitle;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppDimensions.spacingMd,
        topSpacing,
        AppDimensions.spacingXs,
        AppDimensions.spacingXs,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppDimensions.sectionHeaderMinHeight,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: context.textTheme.titleLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (sub != null) ...[
                      const SizedBox(width: AppDimensions.spacingXs),
                      Text(
                        sub,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (label != null && onAction != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.spacingSm,
                    vertical: AppDimensions.spacingXxs,
                  ),
                ),
                child: Text(label),
              ),
          ],
        ),
      ),
    );
  }
}
