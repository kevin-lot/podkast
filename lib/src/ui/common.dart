import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Closes the sheet or the slide-in page of [context] and all routes above
/// it: "Up next", a menu, a dialog.
void closeSlideUps(BuildContext context) {
  final sheet = ModalRoute.of(context);
  if (sheet is! _SlideUpRoute && sheet is! _SlideInRoute) return;
  // Already closing: popUntil would not meet it and would close more.
  if (!sheet!.isActive) return;
  var closed = false;
  Navigator.of(context).popUntil((route) {
    if (closed) return true;
    closed = route == sheet;
    return false;
  });
}

/// Opens a screen that slides in from the left edge, where the side player
/// is (landscape). A swipe to the left closes it.
Route<void> slideInRoute(BuildContext context, WidgetBuilder builder) =>
    _SlideInRoute(
      builder: builder,
      transitionDuration: motionDuration(context, _SlideInRoute.duration),
    );

/// Opens a screen as a full-height sheet that slides up. A [controller] lets
/// the mini player move it; the route disposes of it.
Route<void> slideUpRoute(
  BuildContext context,
  WidgetBuilder builder, {
  AnimationController? controller,
}) => _SlideUpRoute(
  // The screen's own colour, so the drag handle strip blends in.
  backgroundColor: Theme.of(context).colorScheme.surface,
  builder: (context) => PullDownToClose(child: builder(context)),
  // Full width on wide windows too (sheets cap it at 640 by default).
  constraints: const BoxConstraints(),
  enableDrag: true,
  isScrollControlled: true,
  sheetAnimationStyle:
      motionDuration(context, kThemeAnimationDuration) == Duration.zero
      ? AnimationStyle.noAnimation
      : null,
  showDragHandle: true,
  transitionAnimationController: controller,
  useSafeArea: true,
);

/// A screen title with a muted count after it: "Subscriptions  12".
class CountedTitle extends StatelessWidget {
  const CountedTitle({
    super.key,
    required this.count,
    required this.title,
    this.style,
    this.tooltip,
  });

  /// Hidden while unknown (e.g. before the first scan).
  final int? count;

  final TextStyle? style;
  final String title;

  /// Says what [count] counts.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final row = Row(
      mainAxisSize: .min,
      children: [
        // A long title (a folder path) shortens; the count stays visible.
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 8),
          Text(
            '$count',
            style: style?.copyWith(color: muted, fontWeight: FontWeight.normal),
          ),
        ],
      ],
    );
    return tooltip == null || count == null
        ? row
        : Tooltip(message: tooltip!, child: row);
  }
}

/// The line between rows of episode lists.
class ListDivider extends StatelessWidget {
  const ListDivider({super.key});

  @override
  Widget build(BuildContext context) => const Divider(height: 1);
}

/// Closes the enclosing route when a list inside is pulled down past its
/// top, so a sheet whose content scrolls can still be swiped away.
class PullDownToClose extends StatefulWidget {
  const PullDownToClose({super.key, required this.child});

  /// How far to pull past the top, in logical pixels.
  static const threshold = 80.0;

  final Widget child;

  @override
  State<PullDownToClose> createState() => _PullDownToCloseState();
}

class _PullDownToCloseState extends State<PullDownToClose> {
  var _pulled = 0.0;

  @override
  Widget build(BuildContext context) =>
      NotificationListener(onNotification: _onScroll, child: widget.child);

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    switch (notification) {
      case OverscrollNotification(:final overscroll, :final dragDetails)
          when overscroll < 0 && dragDetails != null:
        _pulled -= overscroll;
        if (_pulled > PullDownToClose.threshold) {
          _pulled = 0;
          Navigator.of(context).maybePop();
        }
      case ScrollEndNotification():
        _pulled = 0;
      default:
        break;
    }
    return false;
  }
}

/// A full page that follows a horizontal swipe, as a sheet follows a vertical
/// one (see [slideInRoute]).
class _SlideInRoute extends PageRoute<void> {
  _SlideInRoute({required this.builder, required this.transitionDuration});

  static const duration = Duration(milliseconds: 300);

  static const _curve = Easing.emphasizedDecelerate;

  /// In logical pixels per second, as for a bottom sheet.
  static const _flingVelocity = 700.0;

  static final _fromLeft = Tween(begin: const Offset(-1, 0), end: Offset.zero);

  /// The page follows the finger: from the start to the end of a drag.
  var _dragging = false;

  final WidgetBuilder builder;

  @override
  final Duration transitionDuration;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final width = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      onHorizontalDragEnd: _release,
      onHorizontalDragStart: (_) => _grab(),
      onHorizontalDragUpdate: (details) => _drag(details, width),
      child: builder(context),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Linear under the finger, so the page does not lag behind it.
    final moves = navigator?.userGestureInProgress ?? false
        ? animation
        : animation.drive(CurveTween(curve: _curve));
    return SlideTransition(position: moves.drive(_fromLeft), child: child);
  }

  @override
  void dispose() {
    // Removed during a swipe: the end of the drag never comes.
    if (_dragging) navigator?.didStopUserGesture();
    super.dispose();
  }

  void _drag(DragUpdateDetails details, double width) {
    // Closed by the app during the swipe: its exit animation goes on.
    if (!_dragging || !isCurrent) return;
    controller!.value += details.primaryDelta! / width;
  }

  void _grab() {
    // Already closing, or under "Up next": the swipe is not for this page.
    if (!isCurrent) return;
    _dragging = true;
    final navigator = this.navigator!;
    // Where the curve put the page, so it does not jump while it opens.
    if (!navigator.userGestureInProgress) {
      controller!.value = _curve.transform(controller!.value);
    }
    navigator.didStartUserGesture();
  }

  void _release(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final controller = this.controller!;
    final navigator = this.navigator!;
    final velocity = details.primaryVelocity ?? 0;
    final closes = switch ((isCurrent, velocity.abs() >= _flingVelocity)) {
      // Closed by the app, or covered by a new route, during the swipe.
      (false, _) => !isActive,
      (true, true) => velocity < 0,
      (true, false) => controller.value < 0.5,
    };
    if (closes && isCurrent) navigator.pop();
    if (!closes) controller.forward();
    if (!controller.isAnimating) {
      navigator.didStopUserGesture();
      return;
    }
    // Linear to the end too: a curve from here would make the page jump.
    void ended(AnimationStatus status) {
      if (status.isAnimating) return;
      controller.removeStatusListener(ended);
      navigator.didStopUserGesture();
    }

    controller.addStatusListener(ended);
  }
}

/// A sheet that disposes the controller it is given (see [slideUpRoute]).
class _SlideUpRoute extends ModalBottomSheetRoute<void> {
  _SlideUpRoute({
    required super.builder,
    required super.isScrollControlled,
    super.backgroundColor,
    super.constraints,
    super.enableDrag,
    super.sheetAnimationStyle,
    super.showDragHandle,
    super.transitionAnimationController,
    super.useSafeArea,
  });

  @override
  void dispose() {
    super.dispose();
    transitionAnimationController?.dispose();
  }
}
