import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/theme.dart';
import '../features/equalizer/domain/equalizer_engine.dart';
import '../features/equalizer/domain/equalizer_repository.dart';
import '../features/favorites/domain/favorites_repository.dart';
import '../features/library/domain/library_repository.dart';
import '../features/player/domain/audio_playback_engine.dart';
import '../features/playlists/domain/playlist_repository.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';

/// Root widget for the SonicFlow application.
class SonicFlowApp extends StatelessWidget {
  const SonicFlowApp({
    super.key,
    this.libraryRepository,
    this.playlistRepository,
    this.favoritesRepository,
    this.equalizerRepository,
    this.equalizerBackend,
    this.playbackEngine,
  });

  /// Optional dependency overrides for tests.
  final LibraryRepository? libraryRepository;
  final PlaylistRepository? playlistRepository;
  final FavoritesRepository? favoritesRepository;
  final EqualizerRepository? equalizerRepository;
  final EqualizerAudioBackend? equalizerBackend;
  final AudioPlaybackEngine? playbackEngine;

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
        playlistRepository: playlistRepository,
        favoritesRepository: favoritesRepository,
        equalizerRepository: equalizerRepository,
        equalizerBackend: equalizerBackend,
        playbackEngine: playbackEngine,
      ),
    );
  }
}
