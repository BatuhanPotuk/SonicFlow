import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_placeholder.dart';

/// Playlists tab placeholder.
class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const TabPlaceholderView(
      title: 'Çalma Listeleri',
      icon: Icons.queue_music_rounded,
      message:
          'Çalma listesi oluşturma ve düzenleme ilerleyen günlerde eklenecek.',
    );
  }
}
