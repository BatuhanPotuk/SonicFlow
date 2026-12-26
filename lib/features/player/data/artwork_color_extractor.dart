import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';

/// Lightweight, package-free dominant color extractor for Now Playing's subtle
/// ambient background wash.
///
/// Rules enforced:
/// - Only extracts from real album artwork (`filePath` or `assetPath`); returns
///   `null` when a track has no artwork so SonicFlow's default `#101116` theme
///   is preserved.
/// - Clamps saturation and lightness aggressively into a deep dark tint so all
///   foreground text (`#F4F4F5` and `#9295A3`) strictly maintains >= 4.5:1 WCAG
///   contrast without heavy blurs.
/// - Decodes down to a 24x24 buffer and caches results in memory for O(1) track
///   re-visits.
abstract final class ArtworkColorExtractor {
  static const int _sampleSide = 24;
  static const int _maxCacheEntries = 40;

  static final Map<String, Color?> _cache = <String, Color?>{};

  /// Extracts a WCAG-safe dark ambient tint from [filePath] or [assetPath].
  static Future<Color?> extractTint({
    String? filePath,
    String? assetPath,
  }) async {
    final cacheKey = _buildCacheKey(filePath: filePath, assetPath: assetPath);
    if (cacheKey == null) return null;
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey];
    }

    try {
      final bytes = await _loadBytes(filePath: filePath, assetPath: assetPath);
      if (bytes == null || bytes.isEmpty) {
        _storeCache(cacheKey, null);
        return null;
      }

      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: _sampleSide,
        targetHeight: _sampleSide,
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      image.dispose();
      codec.dispose();

      if (byteData == null) {
        _storeCache(cacheKey, null);
        return null;
      }

      final rawDominant = _averageChromaticColor(byteData.buffer.asUint8List());
      final safeTint =
          rawDominant == null ? null : toSafeAmbientTint(rawDominant);
      _storeCache(cacheKey, safeTint);
      return safeTint;
    } catch (_) {
      _storeCache(cacheKey, null);
      return null;
    }
  }

  /// Transforms any raw sampled artwork color into a low-saturation, deep dark
  /// wash blended with [AppColors.background] so `#F4F4F5` and `#9295A3` text
  /// always keep >= 4.5:1 WCAG contrast.
  @visibleForTesting
  static Color toSafeAmbientTint(Color raw) {
    final hsl = HSLColor.fromColor(raw);
    final clamped = hsl
        .withSaturation(math.min(hsl.saturation, 0.34))
        .withLightness(hsl.lightness.clamp(0.11, 0.16))
        .toColor();
    return Color.lerp(AppColors.background, clamped, 0.55) ??
        AppColors.background;
  }

  /// Computes WCAG 2.2 contrast ratio between [foreground] and [background].
  @visibleForTesting
  static double contrastRatio(Color foreground, Color background) {
    final l1 = foreground.computeLuminance();
    final l2 = background.computeLuminance();
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }

  static String? _buildCacheKey({String? filePath, String? assetPath}) {
    if (!kIsWeb && filePath != null && filePath.isNotEmpty) {
      return 'file:$filePath';
    }
    if (assetPath != null && assetPath.isNotEmpty) {
      return 'asset:$assetPath';
    }
    return null;
  }

  static Future<Uint8List?> _loadBytes({
    String? filePath,
    String? assetPath,
  }) async {
    if (!kIsWeb && filePath != null && filePath.isNotEmpty) {
      final file = File(filePath);
      if (await file.exists()) {
        return file.readAsBytes();
      }
    }
    if (assetPath != null && assetPath.isNotEmpty) {
      final data = await rootBundle.load(assetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    return null;
  }

  static Color? _averageChromaticColor(Uint8List rgba) {
    double rSum = 0;
    double gSum = 0;
    double bSum = 0;
    double totalWeight = 0;

    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 128) continue;

      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];

      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final chroma = (maxC - minC) / 255.0;
      final luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0;

      // Favor mid-tone chromatic pixels; down-weight near-black/near-white noise.
      final lumaWeight =
          (luma > 0.08 && luma < 0.92) ? 1.0 : 0.25;
      final weight = (0.15 + chroma * 2.2) * lumaWeight;

      rSum += r * weight;
      gSum += g * weight;
      bSum += b * weight;
      totalWeight += weight;
    }

    if (totalWeight <= 0) return null;

    return Color.fromARGB(
      255,
      (rSum / totalWeight).round().clamp(0, 255),
      (gSum / totalWeight).round().clamp(0, 255),
      (bSum / totalWeight).round().clamp(0, 255),
    );
  }

  static void _storeCache(String key, Color? value) {
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = value;
  }
}
