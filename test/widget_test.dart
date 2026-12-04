import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ses/app/app.dart';
import 'package:ses/core/constants/app_constants.dart';
import 'package:ses/core/theme/theme.dart';

void main() {
  testWidgets('SonicFlowApp mounts with dark-first design system theme', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SonicFlowApp());

    expect(find.text(AppConstants.appName), findsOneWidget);

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final theme = materialApp.theme;

    expect(theme, isNotNull);
    expect(theme!.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.colorScheme.surface, AppColors.surface);
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.colorScheme.secondary, AppColors.secondary);
    expect(theme.colorScheme.onSurface, AppColors.textPrimary);
    expect(theme.colorScheme.onSurfaceVariant, AppColors.textSecondary);
  });
}
