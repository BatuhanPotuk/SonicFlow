import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/menu_button.dart';
import '../../../../shared/widgets/sonicflow_logo.dart';

/// Floating home app bar: menu · SonicFlow brand · search.
class HomeAppBar extends StatelessWidget {
  const HomeAppBar({super.key, required this.onSearchTap});

  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      floating: true,
      snap: true,
      centerTitle: true,
      leading: const MenuButton(),
      title: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SonicFlowLogo(size: AppDimensions.logoSizeSm),
          SizedBox(width: AppDimensions.spacingXs),
          Flexible(
            child: Text(
              AppConstants.appName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search_rounded),
          tooltip: 'Ara',
          onPressed: onSearchTap,
        ),
        const SizedBox(width: AppDimensions.spacingXxs),
      ],
    );
  }
}
