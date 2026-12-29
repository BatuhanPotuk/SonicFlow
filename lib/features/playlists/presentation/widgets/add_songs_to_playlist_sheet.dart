import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/widgets/album_artwork.dart';
import '../../../library/domain/song.dart';

/// Multi-select bottom sheet allowing the user to pick one or more library
/// tracks to append into a playlist while visually blocking duplicates.
class AddSongsToPlaylistSheet extends StatefulWidget {
  const AddSongsToPlaylistSheet({
    super.key,
    required this.playlistName,
    required this.librarySongs,
    required this.existingSongIds,
  });

  final String playlistName;
  final List<Song> librarySongs;
  final Set<String> existingSongIds;

  static Future<List<Song>?> show(
    BuildContext context, {
    required String playlistName,
    required List<Song> librarySongs,
    required Set<String> existingSongIds,
  }) {
    return showModalBottomSheet<List<Song>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => AddSongsToPlaylistSheet(
        playlistName: playlistName,
        librarySongs: librarySongs,
        existingSongIds: existingSongIds,
      ),
    );
  }

  @override
  State<AddSongsToPlaylistSheet> createState() =>
      _AddSongsToPlaylistSheetState();
}

class _AddSongsToPlaylistSheetState extends State<AddSongsToPlaylistSheet> {
  final Set<String> _selectedIds = <String>{};

  void _toggle(Song song) {
    if (widget.existingSongIds.contains(song.id)) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selectedIds.remove(song.id)) {
        _selectedIds.add(song.id);
      }
    });
  }

  void _confirm() {
    HapticFeedback.lightImpact();
    final chosen = widget.librarySongs
        .where((song) => _selectedIds.contains(song.id))
        .toList(growable: false);
    Navigator.of(context).pop(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    final selectedCount = _selectedIds.length;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppDimensions.spacingSm),
            Center(
              child: ExcludeSemantics(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: AppColors.border,
                    borderRadius: AppDimensions.borderRadiusFull,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.spacingMd,
                AppDimensions.spacingSm,
                AppDimensions.spacingXs,
                AppDimensions.spacingXs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Şarkı Ekle',
                          style: context.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.playlistName,
                          style: context.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Kapat',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(),
            if (widget.librarySongs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppDimensions.spacingXl),
                child: Center(
                  child: Text(
                    'Kütüphanede eklenecek şarkı yok. Önce MP3 dosyası içe aktarın.',
                    style: context.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.librarySongs.length,
                  itemBuilder: (context, index) {
                    final song = widget.librarySongs[index];
                    final alreadyAdded =
                        widget.existingSongIds.contains(song.id);
                    final selected = _selectedIds.contains(song.id);

                    return Material(
                      color: selected
                          ? AppColors.activeTrackRow
                          : Colors.transparent,
                      child: InkWell(
                        onTap: alreadyAdded ? null : () => _toggle(song),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AppDimensions.trackRowMinHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimensions.spacingMd,
                              vertical: AppDimensions.spacingXs - 1,
                            ),
                            child: Row(
                              children: [
                                AlbumArtwork(
                                  colorIndex: song.artworkIndex,
                                  filePath: song.coverPath,
                                  assetPath: song.coverAsset,
                                  size: 44,
                                  borderRadius: AppDimensions.borderRadiusSm,
                                ),
                                const SizedBox(width: AppDimensions.spacingSm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        song.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textTheme.titleSmall
                                            ?.copyWith(
                                          color: alreadyAdded
                                              ? AppColors.textMuted
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        alreadyAdded
                                            ? 'Zaten listede · ${song.artist}'
                                            : song.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textTheme.bodySmall
                                            ?.copyWith(
                                          color: alreadyAdded
                                              ? AppColors.primaryLight
                                              : AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppDimensions.spacingXs),
                                if (alreadyAdded)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    size: AppDimensions.iconSm,
                                    color: AppColors.primary,
                                    semanticLabel: 'Zaten listede',
                                  )
                                else
                                  Checkbox(
                                    value: selected,
                                    activeColor: AppColors.primary,
                                    checkColor: AppColors.onPrimary,
                                    onChanged: (_) => _toggle(song),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (widget.librarySongs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spacingMd,
                  AppDimensions.spacingSm,
                  AppDimensions.spacingMd,
                  AppDimensions.spacingMd,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: selectedCount > 0 ? _confirm : null,
                    child: Text(
                      selectedCount == 0
                          ? 'Şarkı Seçin'
                          : '$selectedCount Şarkı Ekle',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
