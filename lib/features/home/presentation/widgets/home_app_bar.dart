import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/menu_button.dart';
import '../../../../shared/widgets/sonicflow_logo.dart';

/// Floating home app bar: menu · SonicFlow brand · MP3 import + search.
class HomeAppBar extends StatelessWidget {
  const HomeAppBar({
    super.key,
    required this.onImportTap,
    required this.onSearchTap,
    this.isImporting = false,
  });

  final VoidCallback onImportTap;
  final VoidCallback onSearchTap;
  final bool isImporting;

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
          icon: isImporting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryLight,
                  ),
                )
              : const Icon(Icons.library_add_outlined),
          tooltip: 'MP3 dosyası ekle',
          onPressed: isImporting ? null : onImportTap,
        ),
        IconButton(
          icon: const Icon(Icons.search_rounded),
          tooltip: 'Ara',
          onPressed: onSearchTap,
        ),
      ],
    );
  }
}
