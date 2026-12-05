import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/theme.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';

/// Root widget for the SonicFlow application.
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
      initialRoute: AppRoutes.home,
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}
