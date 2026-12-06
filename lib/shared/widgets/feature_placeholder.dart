import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../extensions/context_extensions.dart';
import 'menu_button.dart';

/// Centered, honest "not built yet" state for upcoming sections.
class FeaturePlaceholder extends StatelessWidget {
  const FeaturePlaceholder({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppDimensions.spacingXxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: AppDimensions.placeholderIconContainer,
              height: AppDimensions.placeholderIconContainer,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(
                icon,
                size: AppDimensions.iconXl,
                color: AppColors.primaryLight,
              ),
            ),
            const SizedBox(height: AppDimensions.spacingLg),
            Text(
              title,
              style: context.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppDimensions.spacingXs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                message,
                style: context.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Typed arguments for [PlaceholderPage].
class PlaceholderPageArgs {
  const PlaceholderPageArgs({
    required this.title,
    required this.icon,
    required this.message,
  });

  final String title;
  final IconData icon;
  final String message;
}

/// Full-screen pushed route for destinations that are not built yet.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key, required this.args});

  final PlaceholderPageArgs args;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(args.title)),
      body: SafeArea(
        child: FeaturePlaceholder(
          icon: args.icon,
          title: args.title,
          message: args.message,
        ),
      ),
    );
  }
}

/// Bottom-navigation tab body for sections that are not built yet.
/// Keeps the hamburger menu so the drawer stays reachable from every tab.
class TabPlaceholderView extends StatelessWidget {
  const TabPlaceholderView({
    super.key,
    required this.title,
    required this.icon,
    required this.message,
  });

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          leading: const MenuButton(),
          title: Text(title),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: FeaturePlaceholder(icon: icon, title: title, message: message),
        ),
      ],
    );
  }
}
