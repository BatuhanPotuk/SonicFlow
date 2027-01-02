import 'equalizer_models.dart';

/// Platform-neutral contract between [EqualizerController] and the real audio
/// DSP pipeline attached to SonicFlow's single `AudioPlayer`.
abstract interface class EqualizerAudioBackend {
  /// Latest hardware capability snapshot (band count, real frequencies, dB range).
  EqualizerHardwareInfo get currentHardwareInfo;

  /// Emits whenever the audio session attaches/changes or hardware capabilities
  /// resolve so the controller can re-apply active gains without losing settings.
  Stream<EqualizerHardwareInfo> get hardwareInfoStream;

  /// Applies the equalizer's live DSP parameters to the active audio session.
  ///
  /// When [enabled] is `false`, bypasses all effects cleanly so audio returns
  /// to its unmodified original output.
  Future<void> applyParameters({
    required bool enabled,
    required List<double> effectiveBandGainsDb,
    required double preampDb,
  });

  Future<void> dispose();
}
