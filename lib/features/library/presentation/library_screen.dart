import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_placeholder.dart';

/// Library tab. Real track listing arrives with MP3 import (Day 3–4).
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const TabPlaceholderView(
      title: 'Kütüphane',
      icon: Icons.library_music_rounded,
      message:
          'Tüm şarkılar, albümler, sanatçılar ve klasörler MP3 içe aktarma '
          'tamamlandığında (3–4. gün) burada listelenecek.',
    );
  }
}
