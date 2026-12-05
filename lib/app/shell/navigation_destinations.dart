import 'package:flutter/material.dart';

/// Bottom navigation tabs (Musicolet-style, kept to four).
enum AppTab {
  home('Ana Sayfa', Icons.home_outlined, Icons.home_rounded),
  library(
    'Kütüphane',
    Icons.library_music_outlined,
    Icons.library_music_rounded,
  ),
  playlists(
    'Çalma Listeleri',
    Icons.queue_music_outlined,
    Icons.queue_music_rounded,
  ),
  settings('Ayarlar', Icons.settings_outlined, Icons.settings_rounded);

  const AppTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// AIMP-style drawer category groups.
enum DrawerSection {
  music('MÜZİK'),
  audioTools('SES ARAÇLARI'),
  app('UYGULAMA');

  const DrawerSection(this.label);

  final String label;
}

const String _libraryLater =
    'Bu görünüm müzik kütüphanesi bağlandığında (4. gün) gerçek şarkılarınla dolacak.';
const String _playbackLater =
    'Bu liste müzik oynatma altyapısı hazır olduğunda otomatik olarak dolacak.';
const String _toolsLater = 'Ses araçları ilerleyen haftalarda geliştirilecek.';

/// Every drawer entry. Entries with a [tab] switch the bottom navigation;
/// the rest open an honest placeholder page until their feature is built.
enum DrawerDestination {
  home(
    'Ana Sayfa',
    Icons.home_outlined,
    Icons.home_rounded,
    DrawerSection.music,
    tab: AppTab.home,
  ),
  allSongs(
    'Tüm Şarkılar',
    Icons.music_note_outlined,
    Icons.music_note_rounded,
    DrawerSection.music,
    tab: AppTab.library,
  ),
  albums(
    'Albümler',
    Icons.album_outlined,
    Icons.album_rounded,
    DrawerSection.music,
    message: _libraryLater,
  ),
  artists(
    'Sanatçılar',
    Icons.person_outline_rounded,
    Icons.person_rounded,
    DrawerSection.music,
    message: _libraryLater,
  ),
  folders(
    'Klasörler',
    Icons.folder_outlined,
    Icons.folder_rounded,
    DrawerSection.music,
    message: _libraryLater,
  ),
  playlists(
    'Çalma Listeleri',
    Icons.queue_music_outlined,
    Icons.queue_music_rounded,
    DrawerSection.music,
    tab: AppTab.playlists,
  ),
  favorites(
    'Favoriler',
    Icons.favorite_outline_rounded,
    Icons.favorite_rounded,
    DrawerSection.music,
    message: _playbackLater,
  ),
  recentlyPlayed(
    'Son Çalınanlar',
    Icons.history_rounded,
    Icons.history_rounded,
    DrawerSection.music,
    message: _playbackLater,
  ),
  audioEditor(
    'Ses Düzenleyici',
    Icons.content_cut_rounded,
    Icons.content_cut_rounded,
    DrawerSection.audioTools,
    isComingSoon: true,
    message: _toolsLater,
  ),
  audioMerger(
    'Ses Birleştirici',
    Icons.call_merge_rounded,
    Icons.call_merge_rounded,
    DrawerSection.audioTools,
    isComingSoon: true,
    message: _toolsLater,
  ),
  equalizer(
    'Ekolayzır',
    Icons.equalizer_rounded,
    Icons.equalizer_rounded,
    DrawerSection.audioTools,
    isComingSoon: true,
    message: _toolsLater,
  ),
  formatConverter(
    'Format Dönüştürücü',
    Icons.transform_rounded,
    Icons.transform_rounded,
    DrawerSection.audioTools,
    isComingSoon: true,
    message: _toolsLater,
  ),
  settings(
    'Ayarlar',
    Icons.settings_outlined,
    Icons.settings_rounded,
    DrawerSection.app,
    tab: AppTab.settings,
  ),
  about(
    'Hakkında',
    Icons.info_outline_rounded,
    Icons.info_rounded,
    DrawerSection.app,
  );

  const DrawerDestination(
    this.label,
    this.icon,
    this.selectedIcon,
    this.section, {
    this.tab,
    this.isComingSoon = false,
    this.message = '',
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final DrawerSection section;
  final AppTab? tab;
  final bool isComingSoon;
  final String message;

  static DrawerDestination forTab(AppTab tab) =>
      values.firstWhere((destination) => destination.tab == tab);
}
