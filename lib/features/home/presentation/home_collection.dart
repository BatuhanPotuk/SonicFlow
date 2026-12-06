import 'package:flutter/material.dart';

/// Song collections surfaced on the home screen.
enum HomeCollection {
  recentlyPlayed('Son Çalınanlar', Icons.history_rounded),
  favorites('Favoriler', Icons.favorite_rounded),
  recentlyAdded('Son Eklenenler', Icons.new_releases_rounded),
  mostPlayed('En Çok Çalınanlar', Icons.trending_up_rounded);

  const HomeCollection(this.label, this.icon);

  final String label;
  final IconData icon;
}
