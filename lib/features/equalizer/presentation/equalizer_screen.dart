import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/extensions/context_extensions.dart';
import '../../../../shared/widgets/pressable_scale.dart';
import '../domain/equalizer_models.dart';
import 'equalizer_controller.dart';
import 'widgets/save_preset_dialog.dart';
import 'widgets/vertical_eq_band_slider.dart';

/// Poweramp-inspired precision paired with Musicolet-style simplicity.
///
/// Renders:
/// - Header with back button, Electric Blue status badge (`Açık` / `Kapalı`),
///   and master enable/disable switch.
/// - Honest hardware backend capability notice (10-band DynamicsProcessing,
///   device native AndroidEqualizer, or clean unsupported banner).
/// - 7 built-in presets + user-saved custom presets with delete support and
///   automatic `"Özel"` indicator when any slider is edited.
/// - Graphic equalizer bands laid out in two crisp 5-band rows (10 bands) or
///   one 5-band row (5-band fallback) — zero horizontal overflow even at 320px/375px.
/// - Bass Boost (`%`), Treble Boost (`%`), and Preamp (`dB`) horizontal controls.
/// - Bottom `Sıfırla` and `Profili Kaydet` actions.
class EqualizerScreen extends StatelessWidget {
  const EqualizerScreen({
    super.key,
    required this.controller,
    required this.onBack,
  });

  final EqualizerController controller;
  final VoidCallback onBack;

  Future<void> _onSavePreset(BuildContext context) async {
    final name = await SaveEqualizerPresetDialog.show(context);
    if (name == null || !context.mounted) return;

    final saved = await controller.saveCustomPreset(name);
    if (!context.mounted) return;

    final error = controller.errorMessage;
    if (error != null) {
      _showSnackBar(context, error);
      controller.clearError();
      return;
    }

    if (saved != null) {
      _showSnackBar(context, '"${saved.name}" profili kaydedildi.');
    }
  }

  Future<void> _onDeletePreset(
    BuildContext context,
    EqualizerPreset preset,
  ) async {
    final deleted = await controller.deleteCustomPreset(preset.id);
    if (!context.mounted) return;
    if (deleted) {
      _showSnackBar(context, '"${preset.name}" profili silindi.');
    }
  }

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        final interactive = state.isSupported && state.isEnabled;
        final screenWidth = MediaQuery.sizeOf(context).width;
        final horizontalInset = math.max(
          0.0,
          (screenWidth - AppDimensions.homeMaxContentWidth) / 2,
        );
        final contentPadding = EdgeInsets.symmetric(
          horizontal: horizontalInset + AppDimensions.spacingMd,
        );

        return CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              leading: IconButton(
                onPressed: onBack,
                tooltip: 'Geri',
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: const Text('Ekolayzır'),
              actions: [
                _StatusBadge(
                  isSupported: state.isSupported,
                  isEnabled: state.isEnabled,
                ),
                const SizedBox(width: AppDimensions.spacingXxs),
                Semantics(
                  toggled: state.isEnabled,
                  label: state.isEnabled
                      ? 'Ekolayzırı kapat'
                      : 'Ekolayzırı aç',
                  child: Switch(
                    value: state.isEnabled,
                    activeThumbColor: AppColors.onPrimary,
                    activeTrackColor: AppColors.primary,
                    inactiveThumbColor: AppColors.textSecondary,
                    inactiveTrackColor: AppColors.surfaceElevated,
                    trackOutlineColor: WidgetStateProperty.all(AppColors.border),
                    onChanged: state.isSupported
                        ? (value) {
                            HapticFeedback.lightImpact();
                            controller.setEnabled(value);
                          }
                        : null,
                  ),
                ),
                const SizedBox(width: AppDimensions.spacingXs),
              ],
            ),
            SliverPadding(
              padding: contentPadding,
              sliver: SliverList.list(
                children: [
                  const SizedBox(height: AppDimensions.spacingXs),
                  if (!state.isSupported)
                    _UnsupportedBanner(message: state.backendDescription)
                  else
                    _HardwareInfoCaption(text: state.backendDescription),
                  const SizedBox(height: AppDimensions.spacingSm),

                  // Preset Selector Section
                  _PresetSection(
                    state: state,
                    enabled: state.isSupported,
                    onSelectPreset: (id) {
                      HapticFeedback.selectionClick();
                      controller.selectPreset(id);
                    },
                    onDeleteCustomPreset: (preset) =>
                        _onDeletePreset(context, preset),
                  ),
                  const SizedBox(height: AppDimensions.spacingMd),

                  // Graphic Equalizer Band Card (5+5 rows for 10 bands, or 1 row for 5)
                  _GraphicEqualizerCard(
                    bands: state.bands,
                    minDecibels: state.minDecibels,
                    maxDecibels: state.maxDecibels,
                    enabled: interactive,
                    onBandChanged: (index, gain) =>
                        controller.setBandGain(index, gain),
                    onBandChangeEnd: (index, gain) =>
                        controller.setBandGain(index, gain, commit: true),
                  ),
                  const SizedBox(height: AppDimensions.spacingMd),

                  // Bass Boost, Treble Boost & Preamp Card
                  _ToneAndPreampCard(
                    bassBoost: state.bassBoost,
                    trebleBoost: state.trebleBoost,
                    preampDb: state.preampDb,
                    enabled: interactive,
                    onBassChanged: (v) => controller.setBassBoost(v),
                    onBassEnd: (v) => controller.setBassBoost(v, commit: true),
                    onTrebleChanged: (v) => controller.setTrebleBoost(v),
                    onTrebleEnd: (v) =>
                        controller.setTrebleBoost(v, commit: true),
                    onPreampChanged: (v) => controller.setPreampDb(v),
                    onPreampEnd: (v) =>
                        controller.setPreampDb(v, commit: true),
                  ),
                  const SizedBox(height: AppDimensions.spacingMd),

                  // Bottom Actions: Sıfırla & Profili Kaydet
                  Row(
                    children: [
                      Expanded(
                        child: PressableScale(
                          enabled: state.isSupported,
                          pressedScale: 0.97,
                          child: OutlinedButton.icon(
                            onPressed: state.isSupported
                                ? () {
                                    HapticFeedback.selectionClick();
                                    controller.reset();
                                  }
                                : null,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(
                                AppDimensions.buttonMinHeight,
                              ),
                              backgroundColor: AppColors.surface,
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(color: AppColors.border),
                              shape: const RoundedRectangleBorder(
                                borderRadius: AppDimensions.borderRadiusMd,
                              ),
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Sıfırla'),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spacingSm),
                      Expanded(
                        child: PressableScale(
                          enabled: state.isSupported,
                          pressedScale: 0.97,
                          child: ElevatedButton.icon(
                            onPressed: state.isSupported
                                ? () {
                                    HapticFeedback.lightImpact();
                                    _onSavePreset(context);
                                  }
                                : null,
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size.fromHeight(
                                AppDimensions.buttonMinHeight,
                              ),
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              disabledBackgroundColor: AppColors.surfaceElevated,
                              disabledForegroundColor: AppColors.textMuted,
                              shape: const RoundedRectangleBorder(
                                borderRadius: AppDimensions.borderRadiusMd,
                              ),
                            ),
                            icon: const Icon(
                              Icons.bookmark_add_outlined,
                              size: 18,
                            ),
                            label: const Text('Profili Kaydet'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.spacingXl),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.isSupported,
    required this.isEnabled,
  });

  final bool isSupported;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    final label = !isSupported
        ? 'Desteklenmiyor'
        : (isEnabled ? 'Açık' : 'Kapalı');
    final active = isSupported && isEnabled;

    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.stateChange,
      curve: AppMotion.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active ? AppColors.primaryContainer : AppColors.surface,
        borderRadius: AppDimensions.borderRadiusFull,
        border: Border.all(
          color: active
              ? AppColors.primary.withValues(alpha: 0.6)
              : AppColors.border,
        ),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: active ? AppColors.primaryLight : AppColors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _UnsupportedBanner extends StatelessWidget {
  const _UnsupportedBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppDimensions.spacingSm),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppDimensions.borderRadiusMd,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: AppDimensions.iconSm,
            color: AppColors.warning,
          ),
          const SizedBox(width: AppDimensions.spacingSm),
          Expanded(
            child: Text(
              message,
              style: context.textTheme.bodySmall?.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HardwareInfoCaption extends StatelessWidget {
  const _HardwareInfoCaption({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.graphic_eq_rounded,
          size: 14,
          color: AppColors.primaryLight,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: context.textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _PresetSection extends StatelessWidget {
  const _PresetSection({
    required this.state,
    required this.enabled,
    required this.onSelectPreset,
    required this.onDeleteCustomPreset,
  });

  final EqualizerState state;
  final bool enabled;
  final ValueChanged<String> onSelectPreset;
  final ValueChanged<EqualizerPreset> onDeleteCustomPreset;

  @override
  Widget build(BuildContext context) {
    final presets = state.allPresets;
    final isCustomMode =
        state.activePresetId == BuiltInEqualizerPresets.customPresetId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Ses Profili',
                style: context.textTheme.titleSmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppDimensions.borderRadiusSm,
                border: Border.all(
                  color: isCustomMode
                      ? AppColors.primary.withValues(alpha: 0.55)
                      : AppColors.border,
                ),
              ),
              child: Text(
                state.activePresetName,
                style: context.textTheme.labelMedium?.copyWith(
                  color: isCustomMode
                      ? AppColors.primaryLight
                      : AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.spacingXs),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: presets.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppDimensions.spacingXs),
            itemBuilder: (context, index) {
              final preset = presets[index];
              final selected = state.activePresetId == preset.id;
              return _PresetChip(
                preset: preset,
                selected: selected,
                enabled: enabled,
                onTap: () => onSelectPreset(preset.id),
                onDelete: preset.isBuiltIn
                    ? null
                    : () => onDeleteCustomPreset(preset),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.preset,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.onDelete,
  });

  final EqualizerPreset preset;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primaryContainer : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.borderRadiusFull,
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected
              ? AppDimensions.borderWidthFocused
              : AppDimensions.borderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: EdgeInsets.only(
            left: 14,
            right: onDelete != null ? 6 : 14,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 136),
                child: Text(
                  preset.name,
                  style: context.textTheme.labelMedium?.copyWith(
                    color: selected
                        ? AppColors.primaryLight
                        : (enabled
                            ? AppColors.textPrimary
                            : AppColors.textMuted),
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: enabled ? onDelete : null,
                  borderRadius: AppDimensions.borderRadiusFull,
                  child: Tooltip(
                    message: '${preset.name} profilini sil',
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GraphicEqualizerCard extends StatelessWidget {
  const _GraphicEqualizerCard({
    required this.bands,
    required this.minDecibels,
    required this.maxDecibels,
    required this.enabled,
    required this.onBandChanged,
    required this.onBandChangeEnd,
  });

  final List<EqualizerBand> bands;
  final double minDecibels;
  final double maxDecibels;
  final bool enabled;
  final void Function(int index, double gainDb) onBandChanged;
  final void Function(int index, double gainDb) onBandChangeEnd;

  @override
  Widget build(BuildContext context) {
    final splitInTwoRows = bands.length > 5;
    final firstRow = splitInTwoRows ? bands.sublist(0, 5) : bands;
    final secondRow = splitInTwoRows ? bands.sublist(5) : const <EqualizerBand>[];

    return AnimatedOpacity(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.stateChange,
      opacity: enabled ? 1.0 : 0.48,
      child: Container(
        padding: const EdgeInsets.all(AppDimensions.spacingSm),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppDimensions.borderRadiusLg,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Grafik Ekolayzır (${bands.length} Bant)',
                  style: context.textTheme.titleSmall,
                ),
                Text(
                  '${minDecibels.round()} / +${maxDecibels.round()} dB',
                  style: AppTextStyles.duration.copyWith(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.spacingSm),
            if (splitInTwoRows) ...[
              Text(
                'Bas & Alt Orta (31 – 500 Hz)',
                style: context.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppDimensions.spacingXs),
            ],
            _buildBandRow(firstRow),
            if (secondRow.isNotEmpty) ...[
              const SizedBox(height: AppDimensions.spacingMd),
              Text(
                'Orta & Tiz (1k – 16k Hz)',
                style: context.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppDimensions.spacingXs),
              _buildBandRow(secondRow),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBandRow(List<EqualizerBand> rowBands) {
    return Row(
      children: [
        for (var i = 0; i < rowBands.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: VerticalEqBandSlider(
              key: ValueKey('eq-band-${rowBands[i].index}'),
              band: rowBands[i],
              minDecibels: minDecibels,
              maxDecibels: maxDecibels,
              enabled: enabled,
              onChanged: (value) => onBandChanged(rowBands[i].index, value),
              onChangeEnd: (value) => onBandChangeEnd(rowBands[i].index, value),
            ),
          ),
        ],
      ],
    );
  }
}

class _ToneAndPreampCard extends StatelessWidget {
  const _ToneAndPreampCard({
    required this.bassBoost,
    required this.trebleBoost,
    required this.preampDb,
    required this.enabled,
    required this.onBassChanged,
    required this.onBassEnd,
    required this.onTrebleChanged,
    required this.onTrebleEnd,
    required this.onPreampChanged,
    required this.onPreampEnd,
  });

  final double bassBoost;
  final double trebleBoost;
  final double preampDb;
  final bool enabled;
  final ValueChanged<double> onBassChanged;
  final ValueChanged<double> onBassEnd;
  final ValueChanged<double> onTrebleChanged;
  final ValueChanged<double> onTrebleEnd;
  final ValueChanged<double> onPreampChanged;
  final ValueChanged<double> onPreampEnd;

  String _formatPreamp(double db) {
    final rounded = (db * 10).round() / 10.0;
    if (rounded.abs() < 0.05) return '0.0 dB';
    final sign = rounded > 0 ? '+' : '';
    return '$sign${rounded.toStringAsFixed(1)} dB';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.stateChange,
      opacity: enabled ? 1.0 : 0.48,
      child: Container(
        padding: const EdgeInsets.all(AppDimensions.spacingMd),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppDimensions.borderRadiusLg,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bas, Tiz & Preamp',
              style: context.textTheme.titleSmall,
            ),
            const SizedBox(height: AppDimensions.spacingSm),
            _HorizontalEqSliderRow(
              label: 'Bass Boost',
              valueLabel: '%${bassBoost.round()}',
              value: bassBoost,
              min: 0.0,
              max: 100.0,
              divisions: 20,
              enabled: enabled,
              onChanged: onBassChanged,
              onChangeEnd: onBassEnd,
            ),
            const SizedBox(height: AppDimensions.spacingXs),
            _HorizontalEqSliderRow(
              label: 'Treble Boost',
              valueLabel: '%${trebleBoost.round()}',
              value: trebleBoost,
              min: 0.0,
              max: 100.0,
              divisions: 20,
              enabled: enabled,
              onChanged: onTrebleChanged,
              onChangeEnd: onTrebleEnd,
            ),
            const SizedBox(height: AppDimensions.spacingXs),
            _HorizontalEqSliderRow(
              label: 'Preamp',
              valueLabel: _formatPreamp(preampDb),
              value: preampDb,
              min: BuiltInEqualizerPresets.minPreampDb,
              max: BuiltInEqualizerPresets.maxPreampDb,
              divisions: 48,
              enabled: enabled,
              onChanged: onPreampChanged,
              onChangeEnd: onPreampEnd,
            ),
          ],
        ),
      ),
    );
  }
}

class _HorizontalEqSliderRow extends StatelessWidget {
  const _HorizontalEqSliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.enabled,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Fixed-width tabular readout prevents horizontal jitter.
              SizedBox(
                width: 68,
                child: Text(
                  valueLabel,
                  textAlign: TextAlign.end,
                  style: AppTextStyles.duration.copyWith(
                    fontWeight: FontWeight.w600,
                    color: enabled
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
                  ),
                  maxLines: 1,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: Theme.of(context).sliderTheme.copyWith(
                  activeTrackColor:
                      enabled ? AppColors.primary : AppColors.textMuted,
                  inactiveTrackColor: AppColors.border,
                  thumbColor: enabled
                      ? AppColors.primaryLight
                      : AppColors.textMuted,
                  overlayColor: AppColors.seekHalo,
                  trackHeight: 4.0,
                ),
            child: Semantics(
              label: label,
              value: valueLabel,
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                onChanged: enabled ? onChanged : null,
                onChangeEnd: enabled ? onChangeEnd : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
