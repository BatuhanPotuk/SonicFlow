import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Shared shimmer scope driving low-contrast dark skeleton blocks from one
/// single [AnimationController] inside a [RepaintBoundary].
///
/// Automatically pauses when the app moves to background ([WidgetsBindingObserver])
/// and degrades to calm static blocks under Android Reduce Motion.
class _SkeletonShimmerScope extends StatefulWidget {
  const _SkeletonShimmerScope({required this.child});

  final Widget child;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ShimmerInherited>()
        ?.animation;
  }

  @override
  State<_SkeletonShimmerScope> createState() => _SkeletonShimmerScopeState();
}

class _SkeletonShimmerScopeState extends State<_SkeletonShimmerScope>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _isForeground = true;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.skeletonShimmer,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncShimmer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextForeground = state == AppLifecycleState.resumed;
    if (_isForeground != nextForeground) {
      _isForeground = nextForeground;
      _syncShimmer();
    }
  }

  void _syncShimmer() {
    if (!_reduceMotion && _isForeground) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else if (_controller.isAnimating) {
      _controller.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: _ShimmerInherited(
        animation: _reduceMotion ? null : _controller,
        child: widget.child,
      ),
    );
  }
}

class _ShimmerInherited extends InheritedWidget {
  const _ShimmerInherited({
    required this.animation,
    required super.child,
  });

  final Animation<double>? animation;

  @override
  bool updateShouldNotify(covariant _ShimmerInherited oldWidget) =>
      oldWidget.animation != animation;
}

/// Single skeleton placeholder box matching exact target widget geometry.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = AppDimensions.borderRadiusSm,
  });

  final double width;
  final double height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final animation = _SkeletonShimmerScope.maybeOf(context);
    if (animation == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.skeletonBase,
          borderRadius: borderRadius,
        ),
      );
    }

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final sweep = -1.0 + animation.value * 3.0;
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment(sweep - 0.8, 0),
              end: Alignment(sweep + 0.8, 0),
              colors: const [
                AppColors.skeletonBase,
                AppColors.skeletonHighlight,
                AppColors.skeletonBase,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Exact-geometry skeleton for [HomeScreen] so content arrives with zero shift.
class HomeLoadingSkeleton extends StatelessWidget {
  const HomeLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final railHeight = AppDimensions.recentlyPlayedItemWidth +
        7 +
        scaler.scale(19) +
        1 +
        scaler.scale(17) +
        AppDimensions.spacingXxs;
    const cardRadius = BorderRadius.all(
      Radius.circular(AppDimensions.albumCardRadius),
    );

    return ExcludeSemantics(
      child: _SkeletonShimmerScope(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Recently Played header + horizontal album rail.
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppDimensions.spacingMd,
                AppDimensions.spacingXs,
                AppDimensions.spacingMd,
                AppDimensions.spacingXs,
              ),
              child: SkeletonBox(width: 132, height: 18),
            ),
            SizedBox(
              height: railHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.spacingMd,
                ),
                itemCount: 4,
                separatorBuilder: (context, index) =>
                    const SizedBox(width: AppDimensions.spacingSm),
                itemBuilder: (context, index) => const SizedBox(
                  width: AppDimensions.recentlyPlayedItemWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(
                        width: AppDimensions.recentlyPlayedItemWidth,
                        height: AppDimensions.recentlyPlayedItemWidth,
                        borderRadius: cardRadius,
                      ),
                      SizedBox(height: 8),
                      SkeletonBox(width: 96, height: 13),
                      SizedBox(height: 5),
                      SkeletonBox(width: 68, height: 11),
                    ],
                  ),
                ),
              ),
            ),
            // Quick Access asymmetric skeleton matching QuickAccessSection.
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppDimensions.spacingMd,
                AppDimensions.spacingLg,
                AppDimensions.spacingMd,
                AppDimensions.spacingXs,
              ),
              child: SkeletonBox(width: 108, height: 18),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(
                horizontal: AppDimensions.spacingMd,
              ),
              child: Column(
                children: [
                  SkeletonBox(
                    width: double.infinity,
                    height: AppDimensions.trackRowMinHeight,
                    borderRadius: cardRadius,
                  ),
                  SizedBox(height: AppDimensions.spacingXs),
                  Row(
                    children: [
                      Expanded(
                        child: SkeletonBox(
                          width: double.infinity,
                          height: 58,
                          borderRadius: cardRadius,
                        ),
                      ),
                      SizedBox(width: AppDimensions.spacingXs),
                      Expanded(
                        child: SkeletonBox(
                          width: double.infinity,
                          height: 58,
                          borderRadius: cardRadius,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Song list header + track rows matching SongListTile geometry.
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppDimensions.spacingMd,
                AppDimensions.spacingLg,
                AppDimensions.spacingMd,
                AppDimensions.spacingXs,
              ),
              child: SkeletonBox(width: 148, height: 18),
            ),
            for (var i = 0; i < 5; i++) const _SongRowSkeleton(),
          ],
        ),
      ),
    );
  }
}

/// Exact-geometry skeleton for [LibraryScreen] matching [SongListTile] height.
class LibraryLoadingSkeleton extends StatelessWidget {
  const LibraryLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: _SkeletonShimmerScope(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppDimensions.spacingMd,
                AppDimensions.spacingXs,
                AppDimensions.spacingMd,
                AppDimensions.spacingXs,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SkeletonBox(width: 112, height: 18),
                  SkeletonBox(width: 56, height: 14),
                ],
              ),
            ),
            for (var i = 0; i < 8; i++) const _SongRowSkeleton(),
          ],
        ),
      ),
    );
  }
}

class _SongRowSkeleton extends StatelessWidget {
  const _SongRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppDimensions.spacingMd,
        vertical: 1,
      ),
      child: SizedBox(
        height: AppDimensions.trackRowMinHeight,
        child: Row(
          children: [
            SkeletonBox(
              width: AppDimensions.trackRowArtworkSize,
              height: AppDimensions.trackRowArtworkSize,
              borderRadius: AppDimensions.borderRadiusSm,
            ),
            SizedBox(width: AppDimensions.spacingSm),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 164, height: 14),
                  SizedBox(height: 6),
                  SkeletonBox(width: 108, height: 12),
                ],
              ),
            ),
            SizedBox(width: AppDimensions.spacingSm),
            SkeletonBox(width: 34, height: 12),
          ],
        ),
      ),
    );
  }
}
