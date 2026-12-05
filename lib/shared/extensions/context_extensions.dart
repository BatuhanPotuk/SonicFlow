import 'package:flutter/material.dart';

/// Convenience getters for accessing SonicFlow theme tokens via [BuildContext].
extension ThemeContextExtension on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colorScheme => Theme.of(this).colorScheme;
  TextTheme get textTheme => Theme.of(this).textTheme;
}

/// Honest feedback for controls whose feature is not built yet.
extension ComingSoonFeedback on BuildContext {
  void showComingSoon(String feature) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$feature henüz hazır değil. Sonraki günlerde eklenecek.'),
          duration: const Duration(seconds: 2),
        ),
      );
  }
}
