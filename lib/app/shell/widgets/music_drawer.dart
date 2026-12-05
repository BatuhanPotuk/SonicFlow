import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/sonicflow_logo.dart';
import '../navigation_destinations.dart';
import 'drawer_menu_item.dart';

/// AIMP-inspired categorized side menu, opened from the left.
class MusicDrawer extends StatelessWidget {
  const MusicDrawer({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final DrawerDestination selected;
  final ValueChanged<DrawerDestination> onSelected;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            const _DrawerHeader(),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(
                  bottom: AppDimensions.spacingMd,
                ),
                children: [
                  for (final section in DrawerSection.values)
                    ..._buildSection(context, section),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSection(BuildContext context, DrawerSection section) {
    final destinations = DrawerDestination.values.where(
      (destination) => destination.section == section,
    );

    return [
      if (section != DrawerSection.values.first)
        const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppDimensions.spacingLg,
            vertical: AppDimensions.spacingXs,
          ),
          child: Divider(),
        ),
      _SectionLabel(label: section.label),
      for (final destination in destinations)
        DrawerMenuItem(
          icon: destination.icon,
          selectedIcon: destination.selectedIcon,
          label: destination.label,
          selected: destination == selected,
          badge: destination.isComingSoon ? 'Yakında' : null,
          onTap: () {
            Scaffold.of(context).closeDrawer();
            onSelected(destination);
          },
        ),
    ];
  }
}

class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.spacingLg,
        AppDimensions.spacingLg,
        AppDimensions.spacingLg,
        AppDimensions.spacingMd,
      ),
      child: Row(
        children: [
          const SonicFlowLogo(),
          const SizedBox(width: AppDimensions.spacingSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppConstants.appName, style: textTheme.titleLarge),
                const SizedBox(height: 2),
                Text(
                  AppConstants.appTagline,
                  style: textTheme.labelMedium?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.spacingXl,
        AppDimensions.spacingSm,
        AppDimensions.spacingLg,
        AppDimensions.spacingXs,
      ),
      child: Semantics(
        header: true,
        child: Text(label, style: AppTextStyles.sectionOverline),
      ),
    );
  }
}
