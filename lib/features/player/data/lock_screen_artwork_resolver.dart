import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/theme/app_colors.dart';

/// Resolves a readable local `file://` [Uri] for Android MediaSession / lock
/// screen album artwork without adding any external packages.
///
/// Resolution priority:
/// 1. Extracted MP3 embedded cover at [coverPath] (verified to exist on disk)
/// 2. Bundled [coverAsset] copied once into app temporary cache
/// 3. Generated SonicFlow dark default disc cover cached as PNG so the lock
///    screen media card always displays clean artwork when a track has no cover
abstract final class LockScreenArtworkResolver {
  static const int _defaultCoverSide = 512;
  static const String _cacheDirName = 'sonicflow_lockscreen_art';
  static const String _defaultCoverFileName = 'default_cover_v1.png';

  static Uri? _cachedDefaultUri;
  static final Map<String, Uri> _assetCache = <String, Uri>{};

  /// Returns a valid local `file://` [Uri] for [coverPath] / [coverAsset], or
  /// SonicFlow's cached default disc cover if neither is available.
  static Future<Uri?> resolve({
    String? coverPath,
    String? coverAsset,
  }) async {
    if (kIsWeb) return null;

    if (coverPath != null && coverPath.trim().isNotEmpty) {
      try {
        final file = File(coverPath);
        if (await file.exists() && await file.length() > 0) {
          return Uri.file(file.path);
        }
      } catch (_) {}
    }

    if (coverAsset != null && coverAsset.trim().isNotEmpty) {
      final assetUri = await _resolveAssetCover(coverAsset);
      if (assetUri != null) return assetUri;
    }

    return _resolveDefaultCover();
  }

  /// Synchronously returns [Uri.file] if [coverPath] is already known to exist,
  /// or returns the already-cached default URI if available (fast path for
  /// instant lock-screen updates before async fallback generation).
  static Uri? resolveCachedSync({String? coverPath}) {
    if (kIsWeb) return null;
    if (coverPath != null && coverPath.trim().isNotEmpty) {
      try {
        final file = File(coverPath);
        if (file.existsSync() && file.lengthSync() > 0) {
          return Uri.file(file.path);
        }
      } catch (_) {}
    }
    return _cachedDefaultUri;
  }

  static Future<Uri?> _resolveAssetCover(String assetPath) async {
    final cached = _assetCache[assetPath];
    if (cached != null && await File(cached.toFilePath()).exists()) {
      return cached;
    }

    try {
      final dir = await _ensureCacheDir();
      final safeName = assetPath.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final target = File(p.join(dir.path, safeName));
      if (!await target.exists() || await target.length() == 0) {
        final data = await rootBundle.load(assetPath);
        await target.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      final uri = Uri.file(target.path);
      _assetCache[assetPath] = uri;
      return uri;
    } catch (_) {
      return null;
    }
  }

  static Future<Uri?> _resolveDefaultCover() async {
    final existing = _cachedDefaultUri;
    if (existing != null) {
      try {
        if (await File(existing.toFilePath()).exists()) {
          return existing;
        }
      } catch (_) {}
    }

    try {
      final dir = await _ensureCacheDir();
      final target = File(p.join(dir.path, _defaultCoverFileName));
      if (!await target.exists() || await target.length() == 0) {
        final pngBytes = await _renderDefaultCoverPng();
        if (pngBytes == null) return null;
        await target.writeAsBytes(pngBytes, flush: true);
      }
      final uri = Uri.file(target.path);
      _cachedDefaultUri = uri;
      return uri;
    } catch (_) {
      return null;
    }
  }

  static Future<Directory> _ensureCacheDir() async {
    final tempDir = await getTemporaryDirectory();
    final cacheDir = Directory(p.join(tempDir.path, _cacheDirName));
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  /// Renders SonicFlow's understated dark disc cover (512x512 PNG) matching
  /// [AlbumArtwork]'s default fallback aesthetic in SonicFlow's own palette.
  static Future<Uint8List?> _renderDefaultCoverPng() async {
    const double side = _defaultCoverSide * 1.0;
    const center = Offset(side / 2, side / 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, side, side));

    // Deep SonicFlow dark canvas with subtle radial depth.
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, side, side),
      Paint()
        ..shader = const RadialGradient(
          colors: [
            AppColors.primaryContainer,
            AppColors.artworkPlaceholderBg,
            AppColors.background,
          ],
          stops: [0.0, 0.55, 1.0],
        ).createShader(const Rect.fromLTWH(0, 0, side, side)),
    );

    // Matte vinyl disc silhouette.
    canvas.drawCircle(
      center,
      side * 0.34,
      Paint()..color = AppColors.vinylSurface,
    );

    // Subtle concentric grooves.
    final groovePaint = Paint()
      ..color = AppColors.vinylGroove
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    for (final factor in const [0.30, 0.25, 0.20]) {
      canvas.drawCircle(center, side * factor, groovePaint);
    }

    // Violet accent ring + center label.
    canvas.drawCircle(
      center,
      side * 0.14,
      Paint()..color = AppColors.primary.withValues(alpha: 0.24),
    );
    canvas.drawCircle(
      center,
      side * 0.14,
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );

    // Crisp center spindle dot.
    canvas.drawCircle(
      center,
      side * 0.032,
      Paint()..color = AppColors.textPrimary,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(_defaultCoverSide, _defaultCoverSide);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return byteData?.buffer.asUint8List();
  }
}
