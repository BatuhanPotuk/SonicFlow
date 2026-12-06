import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../extensions/context_extensions.dart';

/// Clean empty-library state encouraging the user to import MP3 files.
class EmptyLibraryView extends StatelessWidget {
  const EmptyLibraryView({
    super.key,
    required this.onImportMp3,
    this.isImporting = false,
  });

  final VoidCallback onImportMp3;
  final bool isImporting;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppDimensions.spacingXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: AppDimensions.placeholderIconContainer,
                height: AppDimensions.placeholderIconContainer,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(
                  Icons.library_music_outlined,
                  size: AppDimensions.iconXl,
                  color: AppColors.primaryLight,
                ),
              ),
              const SizedBox(height: AppDimensions.spacingLg),
              Text(
                'Müzik kütüphanen henüz boş',
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.spacingXs),
              Text(
                'Cihazındaki MP3 dosyalarını seçerek SonicFlow kütüphanene '
                'ekle. Eklediğin şarkılar kalıcı olarak saklanır.',
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.spacingXl),
              ElevatedButton.icon(
                onPressed: isImporting ? null : onImportMp3,
                icon: isImporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onPrimary,
                        ),
                      )
                    : const Icon(Icons.audio_file_outlined),
                label: Text(
                  isImporting ? 'İçe aktarılıyor...' : 'MP3 Dosyası Seç',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
