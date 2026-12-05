import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_placeholder.dart';

/// Settings tab placeholder.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const TabPlaceholderView(
      title: 'Ayarlar',
      icon: Icons.settings_rounded,
      message: 'Uygulama ayarları ilerleyen günlerde eklenecek.',
    );
  }
}
