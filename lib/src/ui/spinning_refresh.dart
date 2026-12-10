/// Pull to refresh with an image that turns, in place of the spinner.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Pull to refresh: [mark] comes down and turns with the finger, then spins
/// until [onRefresh] ends. Without animations, it does not turn.
class SpinningRefresh extends StatefulWidget {
  const SpinningRefresh({
    super.key,
    required this.child,
    required this.mark,
    required this.onRefresh,
    this.color,
  });

  /// How far to pull for a full turn and the full size: about where the
  /// refresh starts.
  static const pullFor = 100.0;

  /// Where it stops while the refresh runs, from the top.
  static const restsAt = 24.0;

  static const size = 40.0;

  /// The scroll view to pull.
  final Widget child;

  /// The circle under [mark]: its edge shows around it. The theme's surface
  /// when null.
  final Color? color;

  /// Shown in a circle of [size].
  final Widget mark;

  final RefreshCallback onRefresh;

  @override
  State<SpinningRefresh> createState() => _SpinningRefreshState();
}

class _SpinningRefreshState extends State<SpinningRefresh>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    duration: const Duration(seconds: 1),
    vsync: this,
  );

  /// How far the list is pulled past its top, in logical pixels.
  var _pull = 0.0;

  RefreshIndicatorStatus? _status;

  bool get _pulling =>
      _status == RefreshIndicatorStatus.drag ||
      _status == RefreshIndicatorStatus.armed;

  @override
  Widget build(BuildContext context) {
    final shown =
        _pulling ||
        _status == RefreshIndicatorStatus.snap ||
        _status == RefreshIndicatorStatus.refresh;
    final pulled = _pull / SpinningRefresh.pullFor;
    // A cancelled pull fades where the finger left it. A scroll down from the
    // top is one, with no pull: the mark stays above the list.
    final reach = _pulling || _status == RefreshIndicatorStatus.canceled
        ? pulled.clamp(0.0, 1.0)
        : 1.0;
    final reduced = animationsOff(context);
    return Stack(
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: widget.onRefresh,
          onStatusChange: _onStatus,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
        // Only while pulled, and while it fades out after.
        if (_status != null)
          Positioned(
            left: 0,
            right: 0,
            top:
                -SpinningRefresh.size +
                (SpinningRefresh.restsAt + SpinningRefresh.size) * reach,
            // With no pull, out of sight: its shadow would show under the top.
            child: Offstage(
              offstage: reach == 0,
              child: IgnorePointer(
                child: Center(
                  child: AnimatedOpacity(
                    duration: motionDuration(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    // Faded out: out of the tree.
                    onEnd: () {
                      if (!shown) setState(() => _status = null);
                    },
                    opacity: shown ? 1 : 0,
                    child: AnimatedBuilder(
                      animation: _spin,
                      builder: (context, child) => Transform.rotate(
                        angle: reduced
                            ? 0
                            : 2 * math.pi * (pulled + _spin.value),
                        child: child,
                      ),
                      child: Material(
                        clipBehavior: Clip.antiAlias,
                        color: widget.color,
                        elevation: 3,
                        shape: const CircleBorder(),
                        child: SizedBox.square(
                          dimension: SpinningRefresh.size,
                          child: widget.mark,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  /// Without animations, nothing fades: the mark goes with the status. If
  /// not, the fade's onEnd would call setState during a build.
  bool _goneAtOnce(RefreshIndicatorStatus? status) =>
      animationsOff(context) &&
      switch (status) {
        RefreshIndicatorStatus.done ||
        RefreshIndicatorStatus.canceled ||
        null => true,
        _ => false,
      };

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || !_pulling) return false;
    final more = switch (notification) {
      // Clamping (Android): the list stays, the finger goes on.
      OverscrollNotification(:final overscroll) => -overscroll,
      // Bouncing: the list itself goes past its top.
      ScrollUpdateNotification(:final scrollDelta?)
          when notification.metrics.extentBefore == 0 =>
        -scrollDelta,
      _ => 0.0,
    };
    if (more != 0) setState(() => _pull = math.max(0, _pull + more));
    return false;
  }

  void _onStatus(RefreshIndicatorStatus? status) {
    setState(() => _status = _goneAtOnce(status) ? null : status);
    switch (status) {
      case RefreshIndicatorStatus.drag:
        _pull = 0;
        _spin.value = 0;
      // Snap comes just before the refresh, and the indicator does not
      // always tell the refresh: it spins from the snap.
      case RefreshIndicatorStatus.snap || RefreshIndicatorStatus.refresh:
        if (!animationsOff(context)) _spin.repeat();
      case RefreshIndicatorStatus.armed ||
          RefreshIndicatorStatus.done ||
          RefreshIndicatorStatus.canceled ||
          null:
        _spin.stop();
    }
  }
}
