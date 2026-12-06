import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/theme.dart';
import '../features/library/domain/library_repository.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';

/// Root widget for the SonicFlow application.
class SonicFlowApp extends StatelessWidget {
  const SonicFlowApp({super.key, this.libraryRepository});

  /// Optional repository override for tests.
  final LibraryRepository? libraryRepository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      initialRoute: AppRoutes.home,
      onGenerateRoute: (settings) => AppRouter.onGenerateRoute(
        settings,
        libraryRepository: libraryRepository,
      ),
    );
  }
}
