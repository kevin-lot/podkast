import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Opens a screen as a full-height sheet sliding up from the bottom: the
/// full player and the queue.
///
/// Close it by swiping it down (on its handle, header or any part that
/// doesn't scroll), by pulling a list down once it's at the top, or with
/// the system back gesture.
///
/// A [controller] lets the caller move the sheet: the mini player makes it
/// follow the finger. The route disposes it at its end: the caller may go
/// first. Without animations (see [motionDuration]), the sheet shows and
/// hides at once.
Route<void> slideUpRoute(
  BuildContext context,
  WidgetBuilder builder, {
  AnimationController? controller,
}) => _SlideUpRoute(
  builder: (context) => PullDownToClose(child: builder(context)),
  transitionAnimationController: controller,
  sheetAnimationStyle:
      motionDuration(context, kThemeAnimationDuration) == Duration.zero
      ? AnimationStyle.noAnimation
      : null,
  // The screen's own colour, so the drag handle strip blends in.
  backgroundColor: Theme.of(context).colorScheme.surface,
  isScrollControlled: true,
  useSafeArea: true,
  enableDrag: true,
  showDragHandle: true,
  // Full width on wide windows too (sheets cap it at 640 by default).
  constraints: const BoxConstraints(),
);

/// Closes the sheet of [context] and all routes above it: "Up next", a
/// menu, a dialog.
void closeSlideUps(BuildContext context) {
  final sheet = ModalRoute.of(context);
  // Already closing: popUntil would not meet it and would close more.
  if (sheet is! _SlideUpRoute || !sheet.isActive) return;
  var closed = false;
  Navigator.of(context).popUntil((route) {
    if (closed) return true;
    closed = route == sheet;
    return false;
  });
}

/// A sheet that disposes the controller it is given (see [slideUpRoute]).
class _SlideUpRoute extends ModalBottomSheetRoute<void> {
  _SlideUpRoute({
    required super.builder,
    super.backgroundColor,
    super.constraints,
    super.enableDrag,
    required super.isScrollControlled,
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

/// Closes the enclosing route when a list inside is pulled down past its
/// top, so a sheet whose content scrolls can still be swiped away.
class PullDownToClose extends StatefulWidget {
  const PullDownToClose({super.key, required this.child});

  final Widget child;

  /// How far to pull past the top, in logical pixels.
  static const threshold = 80.0;

  @override
  State<PullDownToClose> createState() => _PullDownToCloseState();
}

class _PullDownToCloseState extends State<PullDownToClose> {
  var _pulled = 0.0;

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

  @override
  Widget build(BuildContext context) =>
      NotificationListener(onNotification: _onScroll, child: widget.child);
}

/// The line between rows of episode lists.
class ListDivider extends StatelessWidget {
  const ListDivider({super.key});

  @override
  Widget build(BuildContext context) => const Divider(height: 1);
}

/// A screen title with a muted count after it: "Subscriptions  12".
class CountedTitle extends StatelessWidget {
  const CountedTitle({
    super.key,
    required this.title,
    required this.count,
    this.style,
    this.tooltip,
  });

  final String title;

  /// Hidden while unknown (e.g. before the first scan).
  final int? count;
  final TextStyle? style;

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
