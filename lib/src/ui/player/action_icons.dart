/// Icons of the full player's actions that move while their setting is on:
/// the speed, the boost, the sleep timer, "Up next" and Cast. Each takes its colour
/// and size from the [IconTheme], as an [Icon] does.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';

/// The boost: a speaker whose [level] waves (from 0 to 3) pulse outward
/// while it is on; the plain volume icon while it is off.
class BoostIcon extends StatelessWidget {
  const BoostIcon({super.key, required this.level});

  final int level;

  static const period = Duration(milliseconds: 1600);

  @override
  Widget build(BuildContext context) {
    if (level == 0) return const Icon(Icons.volume_up_outlined);
    final theme = IconTheme.of(context);
    return Looping(
      period: period,
      running: true,
      builder: (context, time) => CustomPaint(
        key: const ValueKey('boost-waves'),
        foregroundPainter: _WavesPainter(
          color: theme.color ?? Colors.black,
          level: level,
          time: time,
        ),
        child: const Icon(Icons.volume_mute),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  _WavesPainter({required this.color, required this.level, required this.time})
    : super(repaint: time);

  final Color color;
  final int level;
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    // In the 24 px grid of the icon, right of the speaker.
    final scale = size.width / 24;
    final center = Offset(15, 12) * scale;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2 * scale
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < level; i++) {
      // A pulse that goes out from the speaker, wave after wave.
      final pulse = math.max(0.0, math.sin(2 * math.pi * (time.value - i / 5)));
      paint.color = color.withValues(alpha: color.a * (0.35 + 0.65 * pulse));
      final radius = (3.5 + 3 * i) * scale;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -0.9,
        1.8,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavesPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.level != level;
}

/// Cast while it connects: the waves of the icon light up one after
/// another, as a signal that goes out.
class CastConnectingIcon extends StatelessWidget {
  const CastConnectingIcon({super.key});

  static const period = Duration(milliseconds: 1200);

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = theme.size ?? 24;
    return Looping(
      period: period,
      running: true,
      builder: (context, time) => CustomPaint(
        key: const ValueKey('cast-connecting'),
        size: Size.square(size),
        painter: _CastPainter(color: theme.color ?? Colors.black, time: time),
      ),
    );
  }
}

class _CastPainter extends CustomPainter {
  _CastPainter({required this.color, required this.time})
    : super(repaint: time);

  final Color color;
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    // The 24 px grid of Material's cast icon.
    final scale = size.width / 24;
    canvas.scale(scale);
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    // The screen, open at the bottom left for the waves.
    canvas.drawPath(
      Path()
        ..moveTo(2, 8)
        ..lineTo(2, 4)
        ..lineTo(22, 4)
        ..lineTo(22, 20)
        ..lineTo(14, 20),
      line,
    );
    // The dot, then two waves: lit one by one, then all dim again.
    final lit = (time.value * 4).floor();
    Color wave(int i) => color.withValues(alpha: color.a * (i < lit ? 1 : 0.3));
    canvas.drawCircle(const Offset(1, 21), 3, Paint()..color = wave(0));
    for (final (i, radius) in [(1, 6.0), (2, 10.0)]) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(1, 21), radius: radius),
        -math.pi / 2,
        math.pi / 2,
        false,
        line..color = wave(i),
      );
    }
  }

  @override
  bool shouldRepaint(_CastPainter oldDelegate) => oldDelegate.color != color;
}

/// "Up next": while episodes wait, the lines of the list go up one by one,
/// as on a conveyor belt, and the note sways. Still when the queue is
/// empty.
class QueueIcon extends StatelessWidget {
  const QueueIcon({super.key, required this.running});

  final bool running;

  static const period = Duration(milliseconds: 1800);

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = theme.size ?? 24;
    return Looping(
      period: period,
      running: running,
      builder: (context, time) => CustomPaint(
        key: const ValueKey('queue-icon'),
        size: Size.square(size),
        painter: _QueuePainter(color: theme.color ?? Colors.black, time: time),
      ),
    );
  }
}

class _QueuePainter extends CustomPainter {
  _QueuePainter({required this.color, required this.time})
    : super(repaint: time);

  final Color color;
  final Animation<double> time;

  /// The space between two lines of the list.
  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    // The 24 px grid of Material's queue_music icon.
    canvas.scale(size.width / 24);
    final t = time.value;
    final paint = Paint()..color = color;
    // Four lines, so one comes in at the bottom as one leaves at the top.
    for (var k = 0; k < 4; k++) {
      final y = 6 + _gap * k - _gap * t;
      // Faded in at the bottom, out at the top.
      final shown =
          ((y - 3) / 3).clamp(0.0, 1.0) * ((17 - y) / 3).clamp(0.0, 1.0);
      if (shown == 0) continue;
      paint.color = color.withValues(alpha: color.a * shown);
      canvas.drawRect(Rect.fromLTWH(3, y - 1, k == 2 ? 8 : 12, 2), paint);
    }
    // The note sways up and down.
    paint.color = color;
    final note = Offset(0, -1.2 * math.sin(2 * math.pi * t));
    canvas
      ..drawCircle(const Offset(16, 17) + note, 3, paint)
      ..drawRect(Rect.fromLTWH(17, 6, 2, 11).shift(note), paint)
      ..drawRect(Rect.fromLTWH(17, 6, 5, 2).shift(note), paint);
  }

  @override
  bool shouldRepaint(_QueuePainter oldDelegate) => oldDelegate.color != color;
}

/// The sleep timer while it runs: small "z" rise from [child] and fade,
/// one after another.
class SleepZs extends StatelessWidget {
  const SleepZs({super.key, required this.running, required this.child});

  final bool running;
  final Widget child;

  static const period = Duration(milliseconds: 2400);

  @override
  Widget build(BuildContext context) => Looping(
    period: period,
    running: running,
    builder: (context, time) => CustomPaint(
      key: const ValueKey('sleep-zs'),
      foregroundPainter: running
          ? _ZsPainter(
              color: IconTheme.of(context).color ?? Colors.black,
              time: time,
            )
          : null,
      child: child,
    ),
  );
}

class _ZsPainter extends CustomPainter {
  _ZsPainter({required this.color, required this.time}) : super(repaint: time);

  final Color color;
  final Animation<double> time;

  static const _count = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < _count; i++) {
      final p = (time.value + i / _count) % 1;
      // From the top right of the icon, up and to the right, growing.
      final at = Offset(
        size.width * (0.7 + 0.45 * p),
        size.height * (0.25 - 0.7 * p),
      );
      final z = 3 + 3 * p;
      paint.color = color.withValues(alpha: color.a * math.sin(math.pi * p));
      canvas.drawPath(
        Path()
          ..moveTo(at.dx, at.dy)
          ..relativeLineTo(z, 0)
          ..relativeLineTo(-z, z)
          ..relativeLineTo(z, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ZsPainter oldDelegate) => oldDelegate.color != color;
}

/// The speed: wind blows across the gauge while it is not 1×, without
/// end. More streaks, and faster, at a higher speed. Still at 1×.
class SpeedIcon extends StatelessWidget {
  const SpeedIcon({super.key, required this.speed});

  final double speed;

  /// One pass of the wind at 1×; shorter when faster.
  static const period = Duration(milliseconds: 1400);

  @override
  Widget build(BuildContext context) {
    if (speed == 1.0) return const Icon(Icons.speed);
    final color = IconTheme.of(context).color ?? Colors.black;
    return Looping(
      period: period * (1 / speed),
      running: true,
      builder: (context, time) => Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.speed),
          // Wider than the icon: the wind comes from beside it.
          Positioned(
            left: -16,
            right: -16,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('speed-wind'),
                painter: _WindPainter(
                  color: color,
                  // 2 streaks at 0.8×, 7 at 1.3×.
                  lines: ((speed - 0.6) * 10).round().clamp(2, 7),
                  time: time,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WindPainter extends CustomPainter {
  _WindPainter({required this.color, required this.lines, required this.time})
    : super(repaint: time);

  final Color color;
  final int lines;
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.5;
    for (var i = 0; i < lines; i++) {
      // Each streak starts at its own time, so the wind never stops.
      final p = (time.value + i * 0.618) % 1;
      // Lengths that differ from line to line, the same at each pass.
      final length = 6 + 6 * ((i * 37) % 5) / 4;
      final head = size.width - (size.width + length) * p;
      final y = size.height * (i + 1) / (lines + 1);
      paint.color = color.withValues(alpha: color.a * math.sin(math.pi * p));
      canvas.drawLine(Offset(head, y), Offset(head + length, y), paint);
    }
  }

  @override
  bool shouldRepaint(_WindPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.lines != lines;
}
