import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../library/domain/song.dart';
import '../../domain/playlist.dart';
import 'playlist_cover_collage.dart';

/// Outcome returned from [PlaylistPickerSheet].
sealed class PlaylistPickerChoice {
  const PlaylistPickerChoice();
}

final class ExistingPlaylistChoice extends PlaylistPickerChoice {
  const ExistingPlaylistChoice(this.playlist);
  final Playlist playlist;
}

final class CreateNewPlaylistChoice extends PlaylistPickerChoice {
  const CreateNewPlaylistChoice();
}

/// Bottom sheet opened from a song's overflow menu ("Çalma listesine ekle").
class PlaylistPickerSheet extends StatelessWidget {
  const PlaylistPickerSheet({
    super.key,
    required this.song,
    required this.playlists,
  });

  final Song song;
  final List<Playlist> playlists;

  static Future<PlaylistPickerChoice?> show(
    BuildContext context, {
    required Song song,
    required List<Playlist> playlists,
  }) {
    return showModalBottomSheet<PlaylistPickerChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => PlaylistPickerSheet(song: song, playlists: playlists),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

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
                          'Playliste Ekle',
                          style: context.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          song.title,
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
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.spacingMd,
                AppDimensions.spacingXxs,
                AppDimensions.spacingMd,
                AppDimensions.spacingSm,
              ),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context).pop(const CreateNewPlaylistChoice());
                  },
                  icon: const Icon(
                    Icons.add_rounded,
                    color: AppColors.primaryLight,
                  ),
                  label: const Text('Yeni Playlist Oluştur'),
                ),
              ),
            ),
            const Divider(),
            if (playlists.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppDimensions.spacingXl),
                child: Center(
                  child: Text(
                    'Henüz playlist yok. Yukarıdan hemen yeni bir playlist oluşturabilirsin.',
                    style: context.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    final alreadyIn = playlist.containsSong(song.id);

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop(
                            ExistingPlaylistChoice(playlist),
                          );
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AppDimensions.trackRowMinHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimensions.spacingMd,
                              vertical: AppDimensions.spacingXs,
                            ),
                            child: Row(
                              children: [
                                PlaylistCoverCollage(
                                  coverSongs: playlist.coverSongs,
                                  size: 46,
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
                                        playlist.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textTheme.titleSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${playlist.songCount} şarkı',
                                        style: context.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                if (alreadyIn)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppDimensions.spacingXs,
                                      vertical: 4,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primaryContainer,
                                      borderRadius:
                                          AppDimensions.borderRadiusFull,
                                    ),
                                    child: Text(
                                      'Listede',
                                      style: AppTextStyles.labelSmall.copyWith(
                                        color: AppColors.primaryLight,
                                      ),
                                    ),
                                  )
                                else
                                  const Icon(
                                    Icons.add_circle_outline_rounded,
                                    size: AppDimensions.iconSm,
                                    color: AppColors.primaryLight,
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
          ],
        ),
      ),
    );
  }
}
