import 'package:flutter/material.dart';

/// Convenience getters for accessing SonicFlow theme tokens via [BuildContext].
extension ThemeContextExtension on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colorScheme => Theme.of(this).colorScheme;
  TextTheme get textTheme => Theme.of(this).textTheme;
}
