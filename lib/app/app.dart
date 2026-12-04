import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/theme.dart';
import '../shared/extensions/context_extensions.dart';

/// Root widget for the SonicFlow application.
///
/// Day 1 scope: wires the centralized dark-first [AppTheme] and renders a
/// minimal bootstrap placeholder until screens and navigation are built in Day 2.
class SonicFlowApp extends StatelessWidget {
  const SonicFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: const _SonicFlowBootstrapPlaceholder(),
    );
  }
}

class _SonicFlowBootstrapPlaceholder extends StatelessWidget {
  const _SonicFlowBootstrapPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Text(
            AppConstants.appName,
            style: context.textTheme.headlineMedium,
          ),
        ),
      ),
    );
  }
}
