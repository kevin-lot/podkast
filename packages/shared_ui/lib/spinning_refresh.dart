/// Pull to refresh with an image that turns, in place of the spinner.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// [mark] comes down with the finger or while [refreshing], and spins until
/// the refresh ends. Without animations, it does not turn.
class SpinningRefresh extends StatefulWidget {
  const SpinningRefresh({
    super.key,
    required this.child,
    required this.mark,
    required this.onRefresh,
    this.color,
    this.refreshing = false,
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

  /// A refresh that the user did not pull runs, for example the first one.
  final bool refreshing;

  @override
  State<SpinningRefresh> createState() => _SpinningRefreshState();
}

class _SpinningRefreshState extends State<SpinningRefresh>
    with TickerProviderStateMixin {
  /// From above the list to its place, with no finger.
  late final _drop = AnimationController(
    duration: const Duration(milliseconds: 250),
    vsync: this,
  );

  late final _spin = AnimationController(
    duration: const Duration(seconds: 1),
    vsync: this,
  );

  /// How far the list is pulled past its top, in logical pixels.
  var _pull = 0.0;

  /// [SpinningRefresh.refreshing], as the mark follows it.
  var _refreshing = false;

  /// The mark is there for [_refreshing], or fades out after it.
  var _showing = false;

  RefreshIndicatorStatus? _status;

  /// A refresh runs: the mark is at its place and spins.
  bool get _busy =>
      _refreshing ||
      _status == RefreshIndicatorStatus.snap ||
      _status == RefreshIndicatorStatus.refresh;

  bool get _pulling =>
      _status == RefreshIndicatorStatus.drag ||
      _status == RefreshIndicatorStatus.armed;

  /// 0 above the list, 1 at its place. A cancelled pull fades where the finger
  /// left it: above the list for a scroll down from the top.
  double get _reach => _pulling || _status == RefreshIndicatorStatus.canceled
      ? (_pull / SpinningRefresh.pullFor).clamp(0.0, 1.0)
      : _drop.value;

  @override
  Widget build(BuildContext context) {
    final shown = _pulling || _busy;
    final pulled = _pull / SpinningRefresh.pullFor;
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
        // Only while pulled or refreshing, and while it fades out after.
        if (_status != null || _showing)
          AnimatedBuilder(
            animation: _drop,
            builder: (context, child) => Positioned(
              left: 0,
              right: 0,
              top:
                  -SpinningRefresh.size +
                  (SpinningRefresh.restsAt + SpinningRefresh.size) * _reach,
              // With no pull, out of sight: its shadow would show under the
              // top.
              child: Offstage(offstage: _reach == 0, child: child),
            ),
            child: Semantics(
              label: _busy ? 'Updating' : null,
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: Center(
                    child: AnimatedOpacity(
                      duration: motionDuration(
                        context,
                        const Duration(milliseconds: 200),
                      ),
                      // Faded out: out of the tree.
                      onEnd: () {
                        if (shown) return;
                        setState(() {
                          _showing = false;
                          _status = null;
                        });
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
          ),
      ],
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(SpinningRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    _drop.dispose();
    _spin.dispose();
    super.dispose();
  }

  /// Shows or hides the mark when [SpinningRefresh.refreshing] changes.
  void _follow() {
    if (widget.refreshing == _refreshing) {
      _turn();
      return;
    }
    final from = _status == null && !_showing ? 0.0 : _reach;
    _refreshing = widget.refreshing;
    final reduced = animationsOff(context);
    if (_refreshing) {
      // The refresh takes the mark from the finger, where it is.
      if (_pulling || _status == RefreshIndicatorStatus.canceled) {
        _status = null;
      }
      _showing = true;
      _drop.value = reduced ? 1 : from;
      if (!reduced) _drop.forward();
    }
    if (!_refreshing && reduced) _showing = false;
    _turn();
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
    final busy = switch (status) {
      // Snap comes just before the refresh, and the indicator does not
      // always tell the refresh: it spins from the snap.
      RefreshIndicatorStatus.snap || RefreshIndicatorStatus.refresh => true,
      _ => false,
    };
    if (status == RefreshIndicatorStatus.drag) _pull = 0;
    // The mark is already there: the finger does not take it.
    if (_refreshing && !busy) {
      setState(() => _status = null);
      return;
    }
    setState(() => _status = _goneAtOnce(status) ? null : status);
    if (status == RefreshIndicatorStatus.drag) _spin.value = 0;
    if (busy) _drop.value = 1;
    _turn();
  }

  /// Spins while a refresh runs.
  void _turn() {
    if (!_busy || animationsOff(context)) {
      _spin.stop();
      return;
    }
    if (!_spin.isAnimating) _spin.repeat();
  }
}
