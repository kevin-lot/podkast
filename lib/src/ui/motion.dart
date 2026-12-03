/// Small animations shared by the players' and lists' buttons.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Honours the system "remove animations" setting.
Duration motionDuration(BuildContext context, Duration duration) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false
    ? Duration.zero
    : duration;

/// An [IconButton] whose icon nudges in [direction] (a quick turn and
/// back, with a squeeze) when pressed: the ±10 s buttons.
class NudgeIconButton extends StatefulWidget {
  const NudgeIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconSize,
    this.direction = AxisDirection.right,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double? iconSize;

  /// [AxisDirection.left]: counter-clockwise (back), else clockwise.
  final AxisDirection direction;

  @override
  State<NudgeIconButton> createState() => _NudgeIconButtonState();
}

class _NudgeIconButtonState extends State<NudgeIconButton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  /// Out to an eighth of a turn, then back.
  late final _turns = TweenSequence([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 0.125,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.125,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 60,
    ),
  ]).animate(_controller);

  late final _scale = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.85), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 0.85, end: 1.0), weight: 60),
  ]).animate(_controller);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _pressed() {
    _controller.duration = motionDuration(
      context,
      const Duration(milliseconds: 320),
    );
    _controller.forward(from: 0);
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final sign = widget.direction == AxisDirection.left ? -1.0 : 1.0;
    return IconButton(
      tooltip: widget.tooltip,
      iconSize: widget.iconSize,
      onPressed: widget.onPressed == null ? null : _pressed,
      icon: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.rotate(
          angle: sign * _turns.value * 2 * math.pi,
          child: Transform.scale(scale: _scale.value, child: child),
        ),
        child: Icon(widget.icon),
      ),
    );
  }
}

/// [icon] that swaps with a quick scale and fade when it changes: play and
/// pause.
class SwapIcon extends StatelessWidget {
  const SwapIcon(this.icon, {super.key, this.size, this.color});

  final IconData icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionDuration(context, const Duration(milliseconds: 200)),
    switchInCurve: Curves.easeOutBack,
    switchOutCurve: Curves.easeIn,
    transitionBuilder: (child, animation) => ScaleTransition(
      scale: Tween(begin: 0.6, end: 1.0).animate(animation),
      child: FadeTransition(opacity: animation, child: child),
    ),
    child: Icon(icon, key: ValueKey(icon), size: size, color: color),
  );
}

/// The artwork of the podcast [feedUrl], which flies from its tile in the
/// grid to the header of its page, and back. Without animations (see
/// [motionDuration]), it stays in place.
class ArtworkHero extends StatelessWidget {
  const ArtworkHero({super.key, required this.feedUrl, required this.child});

  final Uri feedUrl;
  final Widget child;

  /// One tag for each podcast: a route shows each podcast's artwork once.
  static Object tagOf(Uri feedUrl) => ('artwork', feedUrl);

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return Hero(tag: tagOf(feedUrl), child: child);
  }
}
