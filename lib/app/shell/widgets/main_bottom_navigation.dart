import 'package:flutter/material.dart';

import '../navigation_destinations.dart';

/// Musicolet-inspired four-tab bottom navigation with an animated
/// electric-blue indicator on the selected tab.
class MainBottomNavigation extends StatelessWidget {
  const MainBottomNavigation({
    super.key,
    required this.currentTab,
    required this.onTabSelected,
  });

  final AppTab currentTab;
  final ValueChanged<AppTab> onTabSelected;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return NavigationBar(
      selectedIndex: currentTab.index,
      animationDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
      onDestinationSelected: (index) => onTabSelected(AppTab.values[index]),
      destinations: [
        for (final tab in AppTab.values)
          NavigationDestination(
            icon: Icon(tab.icon),
            selectedIcon: Icon(tab.selectedIcon),
            label: tab.label,
          ),
      ],
    );
  }
}
