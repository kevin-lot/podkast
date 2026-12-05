/// What a podcast's tile shows besides its artwork: the podcast playing,
/// its new episodes, and the episodes left to listen to.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../library/podcast_stats.dart';
import 'motion.dart';
import 'podcast_colors.dart';

/// On the tile of the podcast in the player: a ring in the accent colour
/// and a badge, an equalizer while it plays, a pause sign when paused.
/// Both fade and scale in when the podcast starts.
class NowPlayingMark extends StatelessWidget {
  const NowPlayingMark({
    super.key,
    required this.colors,
    required this.shown,
    required this.playing,
    required this.radius,
    required this.size,
  });

  final ColorScheme colors;
  final bool shown;
  final bool playing;
  final BorderRadius radius;
  final double size;

  @override
  Widget build(BuildContext context) {
    final duration = motionDuration(context, const Duration(milliseconds: 250));
    final badge = (size / 4).clamp(20.0, 32.0);
    return AnimatedOpacity(
      key: const ValueKey('now-playing-mark'),
      opacity: shown ? 1 : 0,
      duration: duration,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: colors.primary, width: 3),
              ),
            ),
          ),
          Positioned(
            right: 6,
            bottom: 6,
            child: AnimatedScale(
              scale: shown ? 1 : 0.4,
              duration: duration,
              curve: Curves.easeOutBack,
              child: Container(
                width: badge,
                height: badge,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: EqualizerBars(
                    color: colors.onPrimary,
                    playing: playing,
                    size: badge * 0.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// On a tile's corner: how many episodes are new (arrived since its page
/// was last open, not started), 9+ from 10.
class NewBadge extends StatelessWidget {
  const NewBadge({super.key, required this.count, required this.colors});

  final int count;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('new-badge'),
    constraints: const BoxConstraints(minWidth: 22),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: colors.primary,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Text(
      count > 9 ? '9+' : '$count',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: colors.onPrimary, fontWeight: FontWeight.bold),
    ),
  );
}

/// Under a tile: episodes started and not finished (a part-filled clock),
/// and episodes not finished at all (a stack of music), each an icon and a
/// number (9+ from 10), in the podcast's colours ([ListeningColors]).
/// Empty until the podcast's episodes are known, so every tile keeps the
/// same height.
class TileCounts extends StatelessWidget {
  const TileCounts({super.key, required this.counts, required this.colors});

  final ListeningCounts? counts;
  final ColorScheme colors;

  static const height = 22.0;

  @override
  Widget build(BuildContext context) {
    final counts = this.counts;
    if (counts == null) return const SizedBox(height: height);
    final (:started, :unplayed, fresh: _) = counts;
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.only(top: 4, left: 2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            key: const ValueKey('tile-counts'),
            children: [
              if (started > 0) ...[
                _Count(
                  icon: Icons.timelapse,
                  count: started,
                  color: colors.started,
                ),
                const SizedBox(width: 10),
              ],
              if (unplayed == 0)
                Icon(Icons.done_all, size: 14, color: colors.unplayed)
              else
                _Count(
                  icon: Icons.library_music,
                  count: unplayed,
                  color: colors.unplayed,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.icon, required this.count, required this.color});

  final IconData icon;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: .min,
    children: [
      Icon(icon, size: 14, color: color),
      const SizedBox(width: 2),
      Text(
        // Short, so the line fits narrow tiles: the tooltip has the number.
        count > 9 ? '9+' : '$count',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    ],
  );
}

/// Three bars that go up and down while [playing], and stay still in
/// pause: the podcast that plays. One small animation, drawn apart from
/// the rest of the screen. Still without animations.
class EqualizerBars extends StatefulWidget {
  const EqualizerBars({
    super.key,
    required this.color,
    required this.playing,
    required this.size,
  });

  final Color color;
  final bool playing;
  final double size;

  /// One loop of the bars.
  static const period = Duration(milliseconds: 1400);

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: EqualizerBars.period,
    // In pause, from the start: bars of different heights.
    value: 0.2,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(EqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Moves while playing, with animations on; else stays where it is.
  void _follow() {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.playing && !still) {
      if (!_controller.isAnimating) _controller.repeat();
      return;
    }
    _controller.stop();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      key: const ValueKey('equalizer'),
      size: Size.square(widget.size),
      painter: _BarsPainter(
        color: widget.color,
        playing: widget.playing,
        time: _controller,
      ),
    ),
  );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({required this.color, required this.playing, required this.time})
    : super(repaint: time);

  final Color color;
  final bool playing;
  final Animation<double> time;

  /// For each bar: how many ups and downs in a loop, and where it starts.
  /// Whole numbers of ups and downs: the loop has no jump.
  static const _waves = [(2, 0.0), (3, 0.35), (1, 0.7)];

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / 5;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    for (final (i, (ups, from)) in _waves.indexed) {
      final wave = math.sin(2 * math.pi * (ups * time.value + from));
      final height = size.height * (0.35 + 0.65 * (0.5 + 0.5 * wave));
      final x = width * (2 * i + 0.5) + width / 2;
      canvas.drawLine(
        Offset(x, size.height - width / 2),
        Offset(x, size.height - height + width / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.playing != playing;
}
