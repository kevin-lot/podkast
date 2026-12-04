import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// A round play button whose outline fills as the episode is listened to:
/// a faint ring, with a purple arc growing clockwise from 12 o'clock.
class ProgressPlayIcon extends StatelessWidget {
  const ProgressPlayIcon({
    super.key,
    required this.fraction,
    required this.icon,
    this.size = 36,
    this.color,
  });

  /// Listened share of the episode, from 0 to 1.
  final double fraction;
  final IconData icon;
  final double size;

  /// The icon's; the scheme's primary by default.
  final Color? color;

  @override
  Widget build(BuildContext context) => ProgressRing(
    fraction: fraction,
    size: size,
    child: SwapIcon(
      icon,
      size: size * 0.55,
      color: color ?? Theme.of(context).colorScheme.primary,
    ),
  );
}

/// A faint ring around [child], with a primary-coloured arc growing
/// clockwise from 12 o'clock: listening progress, download progress.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.fraction,
    required this.size,
    this.strokeWidth = 3,
    this.child,
  });

  /// From 0 to 1.
  final double fraction;
  final double size;
  final double strokeWidth;
  final Widget? child;

  /// How long the ring takes to reach a new [fraction]: it glides, the
  /// steps of a download do not show.
  static const glide = Duration(milliseconds: 400);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        // From the fraction shown to the new one; none at first.
        tween: Tween(end: fraction.clamp(0.0, 1.0)),
        duration: motionDuration(context, glide),
        curve: Curves.easeOut,
        builder: (context, shown, child) => CustomPaint(
          painter: RingPainter(
            fraction: shown,
            track: colors.outlineVariant,
            progress: colors.primary,
            stroke: strokeWidth,
          ),
          child: child,
        ),
        child: Center(child: child),
      ),
    );
  }
}

/// The track and the arc of a [ProgressRing].
@visibleForTesting
class RingPainter extends CustomPainter {
  RingPainter({
    required this.fraction,
    required this.track,
    required this.progress,
    required this.stroke,
  });

  final double fraction;
  final Color track;
  final Color progress;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - stroke / 2,
    );
    Paint ring(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, 2 * math.pi, false, ring(track));
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        ring(progress),
      );
    }
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.fraction != fraction ||
      old.stroke != stroke ||
      old.track != track ||
      old.progress != progress;
}
