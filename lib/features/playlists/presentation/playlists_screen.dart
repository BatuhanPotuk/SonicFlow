import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/menu_button.dart';
import '../../../shared/widgets/pressable_scale.dart';
import '../domain/playlist.dart';
import 'widgets/playlist_cover_collage.dart';

/// Playlists tab screen: bold header + Electric Blue `+` create CTA, pill
/// search bar, and a responsive 2-column square-cover grid.
class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({
    super.key,
    required this.playlists,
    required this.searchQuery,
    required this.isLoading,
    required this.onSearchChanged,
    required this.onCreatePlaylist,
    required this.onOpenPlaylist,
    required this.onPlayPlaylist,
    this.activePlaylistId,
    this.isPlaying = false,
  });

  final List<Playlist> playlists;
  final String searchQuery;
  final bool isLoading;
  final String? activePlaylistId;
  final bool isPlaying;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onCreatePlaylist;
  final ValueChanged<Playlist> onOpenPlaylist;
  final ValueChanged<Playlist> onPlayPlaylist;

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant PlaylistsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != _searchController.text) {
      _searchController.value = TextEditingValue(
        text: widget.searchQuery,
        selection: TextSelection.collapsed(offset: widget.searchQuery.length),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final contentWidth = math.min(screenWidth, AppDimensions.homeMaxContentWidth);
    final horizontalInset = math.max(0.0, (screenWidth - contentWidth) / 2);
    final contentPadding = EdgeInsets.symmetric(horizontal: horizontalInset);

    final hasQuery = widget.searchQuery.trim().isNotEmpty;
    final scaler = MediaQuery.textScalerOf(context);
    const gridGap = 12.0;
    const gridSidePadding = AppDimensions.spacingMd;
    final cardWidth = ((contentWidth - gridSidePadding * 2 - gridGap) / 2)
        .clamp(120.0, 340.0);
    final footerHeight = math.max(
      44.0,
      scaler.scale(19) + 2 + scaler.scale(16) + 4,
    );
    // Cover is square inside 10dp horizontal card padding, plus top/bottom padding.
    final cardExtent = (cardWidth - 20.0) + 10.0 + 10.0 + footerHeight + 10.0;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: contentPadding,
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spacingXs,
                  AppDimensions.spacingXs,
                  AppDimensions.spacingMd,
                  AppDimensions.spacingSm,
                ),
                child: Row(
                  children: [
                    const MenuButton(),
                    const SizedBox(width: AppDimensions.spacingXxs),
                    Expanded(
                      child: Text(
                        'Playlistler',
                        style: context.textTheme.headlineMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spacingXs),
                    PressableScale(
                      pressedScale: 0.94,
                      child: IconButton.filled(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onCreatePlaylist();
                        },
                        tooltip: 'Yeni playlist oluştur',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          fixedSize: const Size.square(44),
                          minimumSize: const Size.square(
                            AppDimensions.minTouchTarget,
                          ),
                          shape: const CircleBorder(),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 24),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: contentPadding,
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spacingMd,
                  0,
                  AppDimensions.spacingMd,
                  AppDimensions.spacingMd,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: widget.onSearchChanged,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Playlist ara...',
                    filled: true,
                    fillColor: AppColors.surface,
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: AppDimensions.iconSm,
                    ),
                    suffixIcon: hasQuery
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              widget.onSearchChanged('');
                            },
                            tooltip: 'Aramayı temizle',
                            icon: const Icon(
                              Icons.close_rounded,
                              size: AppDimensions.iconSm,
                            ),
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.spacingMd,
                      vertical: AppDimensions.spacingSm,
                    ),
                    border: const OutlineInputBorder(
                      borderRadius: AppDimensions.borderRadiusFull,
                      borderSide: BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: const OutlineInputBorder(
                      borderRadius: AppDimensions.borderRadiusFull,
                      borderSide: BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderRadius: AppDimensions.borderRadiusFull,
                      borderSide: BorderSide(
                        color: AppColors.primary,
                        width: AppDimensions.borderWidthFocused,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.isLoading && widget.playlists.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            )
          else if (widget.playlists.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyPlaylistsView(
                hasSearchQuery: hasQuery,
                onCreatePlaylist: widget.onCreatePlaylist,
                onClearSearch: () {
                  _searchController.clear();
                  widget.onSearchChanged('');
                },
              ),
            )
          else ...[
            SliverPadding(
              padding: contentPadding.add(
                const EdgeInsets.symmetric(horizontal: gridSidePadding),
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: gridGap,
                  mainAxisSpacing: gridGap,
                  mainAxisExtent: cardExtent,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final playlist = widget.playlists[index];
                    final isActive = playlist.id == widget.activePlaylistId;
                    return _PlaylistGridCard(
                      key: ValueKey('playlist-card-${playlist.id}'),
                      playlist: playlist,
                      isActive: isActive,
                      isPlaying: isActive && widget.isPlaying,
                      onTap: () => widget.onOpenPlaylist(playlist),
                      onPlayTap: () {
                        HapticFeedback.lightImpact();
                        widget.onPlayPlaylist(playlist);
                      },
                    );
                  },
                  childCount: widget.playlists.length,
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: AppDimensions.spacingXl),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlaylistGridCard extends StatelessWidget {
  const _PlaylistGridCard({
    super.key,
    required this.playlist,
    required this.isActive,
    required this.isPlaying,
    required this.onTap,
    required this.onPlayTap,
  });

  final Playlist playlist;
  final bool isActive;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPlayTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    const cardRadius = BorderRadius.all(Radius.circular(16));

    return PressableScale(
      pressedScale: 0.98,
      child: Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: cardRadius,
          side: BorderSide(
            color: isActive
                ? AppColors.primary.withValues(alpha: 0.65)
                : AppColors.border,
            width: AppDimensions.borderWidth,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: cardRadius,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlaylistCoverCollage(
                  coverSongs: playlist.coverSongs,
                  borderRadius: AppDimensions.borderRadiusMd,
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              playlist.name,
                              style: textTheme.titleSmall?.copyWith(
                                color: isActive
                                    ? AppColors.primaryLight
                                    : AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${playlist.songCount} şarkı',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      PressableScale(
                        enabled: !playlist.isEmpty,
                        pressedScale: 0.92,
                        child: IconButton.filled(
                          onPressed: onPlayTap,
                          tooltip: isPlaying
                              ? '${playlist.name} duraklat'
                              : '${playlist.name} oynat',
                          style: IconButton.styleFrom(
                            backgroundColor: playlist.isEmpty
                                ? AppColors.surfaceHighlight
                                : AppColors.primary,
                            foregroundColor: playlist.isEmpty
                                ? AppColors.textMuted
                                : AppColors.onPrimary,
                            fixedSize: const Size.square(38),
                            minimumSize: const Size.square(38),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            shape: const CircleBorder(),
                          ),
                          icon: Icon(
                            isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyPlaylistsView extends StatelessWidget {
  const _EmptyPlaylistsView({
    required this.hasSearchQuery,
    required this.onCreatePlaylist,
    required this.onClearSearch,
  });

  final bool hasSearchQuery;
  final VoidCallback onCreatePlaylist;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.spacingXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: AppDimensions.placeholderIconContainer,
                height: AppDimensions.placeholderIconContainer,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: AppDimensions.borderRadiusLg,
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  hasSearchQuery
                      ? Icons.search_off_rounded
                      : Icons.queue_music_rounded,
                  size: AppDimensions.iconXl,
                  color: AppColors.primaryLight,
                ),
              ),
              const SizedBox(height: AppDimensions.spacingLg),
              Text(
                hasSearchQuery
                    ? 'Eşleşen playlist bulunamadı'
                    : 'Henüz playlist oluşturmadın',
                style: textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.spacingXs),
              Text(
                hasSearchQuery
                    ? 'Farklı bir arama terimi dene veya aramayı temizle.'
                    : 'Favori şarkılarını ruh hâline göre grupla ve tek dokunuşla sırayla dinle.',
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.spacingLg),
              if (hasSearchQuery)
                OutlinedButton(
                  onPressed: onClearSearch,
                  child: const Text('Aramayı Temizle'),
                )
              else
                ElevatedButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onCreatePlaylist();
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Yeni Playlist Oluştur'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
