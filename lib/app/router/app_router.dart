import 'package:flutter/material.dart';

import '../../features/library/domain/library_repository.dart';
import '../../features/library/domain/song.dart';
import '../../features/player/presentation/now_playing_screen.dart';
import '../../shared/widgets/feature_placeholder.dart';
import '../shell/main_shell.dart';
import 'app_routes.dart';

/// Central route factory with typed arguments.
abstract final class AppRouter {
  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    LibraryRepository? libraryRepository,
  }) {
    final arguments = settings.arguments;

    switch (settings.name) {
      case AppRoutes.nowPlaying:
        if (arguments is Song) {
          return _slideUpRoute(NowPlayingScreen(song: arguments), settings);
        }
      case AppRoutes.placeholder:
        if (arguments is PlaceholderPageArgs) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => PlaceholderPage(args: arguments),
          );
        }
    }

    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => MainShell(repository: libraryRepository),
    );
  }

  /// Bottom-sheet-like entrance used for the Now Playing screen.
  static Route<void> _slideUpRoute(Widget page, RouteSettings settings) {
    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final offset = Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic));
        return SlideTransition(position: animation.drive(offset), child: child);
      },
    );
  }
}
