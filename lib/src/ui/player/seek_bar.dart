/// The full player's seek bar.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../formatting.dart';
import '../motion.dart';

/// The position in the episode: drag to seek (the speaker's, while
/// casting), elapsed and remaining time under it.
class SeekBar extends ConsumerStatefulWidget {
  const SeekBar({super.key, required this.playback});

  final Playback playback;

  @override
  ConsumerState<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<SeekBar> {
  /// How long the thumb takes to reach a new position.
  static const glide = Duration(milliseconds: 250);

  /// Position under the thumb while dragging, so it doesn't jump back.
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    final playback = widget.playback;
    final cast = ref.watch(castStateProvider);
    final status = ref.watch(playbackStatusProvider);
    final playbackAt = ref.watch(playbackPositionProvider);
    // While casting, the speaker's position and length.
    final casting = cast.castingTo != null;
    final totalMs =
        ((casting ? cast.duration : status.duration)?.inMilliseconds ?? 0)
            .toDouble();
    final at = casting ? cast.position : playbackAt;
    final positionMs =
        _dragMs ?? at.inMilliseconds.toDouble().clamp(0.0, totalMs);
    final position = Duration(milliseconds: positionMs.round());
    final remaining = Duration(milliseconds: (totalMs - positionMs).round());
    final text = Theme.of(context).textTheme.labelMedium;

    return Column(
      children: [
        // The thumb glides to a new position (±10 s, a tap on the bar); it
        // follows the finger at once while dragging.
        TweenAnimationBuilder<double>(
          builder: (context, shownMs, _) => Slider(
            max: totalMs == 0 ? 1 : totalMs,
            onChangeEnd: totalMs == 0
                ? null
                : (value) async {
                    final to = Duration(milliseconds: value.round());
                    final caster = ref.read(casterProvider);
                    await (caster.isCasting
                        ? caster.seekTo(to)
                        : playback.seek(to));
                    if (mounted) setState(() => _dragMs = null);
                  },
            onChanged: totalMs == 0
                ? null
                : (value) => setState(() => _dragMs = value),
            secondaryTrackValue: casting
                ? null
                : status.bufferedPosition.inMilliseconds.toDouble().clamp(
                    0.0,
                    totalMs == 0 ? 1 : totalMs,
                  ),
            value: shownMs.clamp(0.0, totalMs == 0 ? 1 : totalMs),
          ),
          curve: Curves.easeOutCubic,
          duration: _dragMs != null
              ? Duration.zero
              : motionDuration(context, glide),
          tween: Tween(end: positionMs),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              Text(formatPosition(position), style: text),
              Text(
                totalMs == 0 ? '--:--' : '-${formatPosition(remaining)}',
                style: text,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
