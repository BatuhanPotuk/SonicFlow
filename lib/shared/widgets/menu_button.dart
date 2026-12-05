import 'package:flutter/material.dart';

/// Hamburger button that opens the app shell's drawer.
class MenuButton extends StatelessWidget {
  const MenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.menu_rounded),
      tooltip: 'Menüyü aç',
      onPressed: () => Scaffold.of(context).openDrawer(),
    );
  }
}
