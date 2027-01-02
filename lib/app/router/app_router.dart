import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';
import '../../features/equalizer/domain/equalizer_engine.dart';
import '../../features/equalizer/domain/equalizer_repository.dart';
import '../../features/favorites/domain/favorites_repository.dart';
import '../../features/library/domain/library_repository.dart';
import '../../features/player/domain/audio_playback_engine.dart';
import '../../features/player/presentation/now_playing_screen.dart';
import '../../features/player/presentation/player_controller.dart';
import '../../features/playlists/domain/playlist_repository.dart';
import '../../features/playlists/presentation/playlist_detail_screen.dart';
import '../../shared/widgets/feature_placeholder.dart';
import '../shell/main_shell.dart';
import 'app_routes.dart';

/// Central route factory with typed arguments.
abstract final class AppRouter {
  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    LibraryRepository? libraryRepository,
    PlaylistRepository? playlistRepository,
    FavoritesRepository? favoritesRepository,
    EqualizerRepository? equalizerRepository,
    EqualizerAudioBackend? equalizerBackend,
    AudioPlaybackEngine? playbackEngine,
  }) {
    final arguments = settings.arguments;

    switch (settings.name) {
      case AppRoutes.nowPlaying:
        if (arguments is NowPlayingArgs) {
          return _slideUpRoute(
            NowPlayingScreen(
              controller: arguments.controller,
              favoritesController: arguments.favoritesController,
              onToggleFavorite: arguments.onToggleFavorite,
            ),
            settings,
          );
        }
        if (arguments is PlayerController) {
          return _slideUpRoute(
            NowPlayingScreen(controller: arguments),
            settings,
          );
        }
      case AppRoutes.playlistDetail:
        if (arguments is PlaylistDetailArgs) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => PlaylistDetailScreen(args: arguments),
          );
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
      builder: (_) => MainShell(
        repository: libraryRepository,
        playlistRepository: playlistRepository,
        favoritesRepository: favoritesRepository,
        equalizerRepository: equalizerRepository,
        equalizerBackend: equalizerBackend,
        playbackEngine: playbackEngine,
      ),
    );
  }

  /// Asymmetric sheet entrance/exit using [AppMotion.easeSheet], degrading
  /// cleanly to an opacity crossfade under reduced-motion preferences.
  static Route<void> _slideUpRoute(Widget page, RouteSettings settings) {
    return PageRouteBuilder<void>(
      settings: settings,
      opaque: false,
      transitionDuration: AppMotion.sheetEnter,
      reverseTransitionDuration: AppMotion.sheetExit,
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) {
          return FadeTransition(opacity: animation, child: child);
        }
        final offset = Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).chain(CurveTween(curve: AppMotion.easeSheet));
        return SlideTransition(position: animation.drive(offset), child: child);
      },
    );
  }
}
