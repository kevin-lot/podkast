/// Building blocks shared by the mini, side and full players: titles, progress, play/pause and seek buttons.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/services.dart';
import '../../providers/state.dart';
import '../../playback/audio_player.dart'
    show fastForwardInterval, rewindInterval;
import '../../playback/playback.dart';
import '../artwork.dart';
import '../motion.dart';

/// Icon size of the mini player's buttons.
const miniIconSize = 32.0;

/// Seeks wherever the episode plays: on the Cast speaker while casting,
/// else on the phone.
Future<void> seekBy(WidgetRef ref, Playback playback, Duration by) {
  final caster = ref.read(casterProvider);
  return caster.isCasting ? caster.seekBy(by) : playback.seekBy(by);
}

/// What the mini player says when nothing is loaded.
class IdleTitles extends StatelessWidget {
  const IdleTitles({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        Text('Nothing playing', style: text.titleSmall?.copyWith(color: muted)),
        Text(
          'Pick an episode to listen',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(color: muted),
        ),
      ],
    );
  }
}

class NowPlayingTitles extends ConsumerWidget {
  const NowPlayingTitles({
    super.key,
    required this.nowPlaying,
    required this.playback,
  });

  final NowPlaying nowPlaying;
  final Playback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final error = ref.watch(playbackStatusProvider.select((s) => s.error));
    final speaker = ref.watch(castStateProvider.select((c) => c.castingTo));
    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        Text(
          nowPlaying.episode.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.titleSmall,
        ),
        Text(
          error ??
              switch (speaker) {
                final speaker? => 'On ${speaker.name}',
                null => nowPlaying.podcast.title,
              },
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(
            color: error == null ? null : Theme.of(context).colorScheme.error,
          ),
        ),
      ],
    );
  }
}

class PlaybackProgressBar extends ConsumerWidget {
  const PlaybackProgressBar({super.key, required this.playback});

  final Playback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cast = ref.watch(castStateProvider);
    final casting = cast.castingTo != null;
    final total =
        (casting
                ? cast.duration
                : ref.watch(playbackStatusProvider.select((s) => s.duration)))
            ?.inMilliseconds ??
        0;
    final at = casting ? cast.position : ref.watch(playbackPositionProvider);
    final value = total == 0 ? 0.0 : at.inMilliseconds / total;
    return LinearProgressIndicator(value: value.clamp(0.0, 1.0), minHeight: 2);
  }
}

class PlayPauseButton extends ConsumerWidget {
  const PlayPauseButton({
    super.key,
    required this.playback,
    this.large = false,
  });

  final Playback playback;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = large ? 64.0 : miniIconSize;
    final cast = ref.watch(castStateProvider);
    final status = ref.watch(playbackStatusProvider);
    if (cast.castingTo != null || cast.isConnecting) {
      final caster = ref.read(casterProvider);
      return _button(
        large: large,
        size: size,
        loading: cast.isConnecting,
        playing: cast.isPlaying,
        onPressed: cast.isPlaying ? caster.pause : caster.play,
      );
    }
    if (status.isLoading) {
      return SizedBox.square(
        // Same footprint as the IconButton it replaces (8 px padding).
        dimension: size + 16,
        child: Padding(
          padding: EdgeInsets.all(large ? 20 : 12),
          child: const CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    final playing = status.playing;
    Future<void> onPressed() async {
      if (playing) return playback.pause();
      if (status.phase == PlayerPhase.completed) {
        await playback.seek(Duration.zero);
      }
      await playback.play();
    }

    return _button(
      large: large,
      size: size,
      playing: playing,
      onPressed: onPressed,
    );
  }

  static Widget _button({
    required bool large,
    required double size,
    required bool playing,
    required VoidCallback onPressed,
    bool loading = false,
  }) {
    if (loading) {
      return SizedBox.square(
        dimension: size + 16,
        child: Padding(
          padding: EdgeInsets.all(large ? 20 : 12),
          child: const CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    final tooltip = playing ? 'Pause' : 'Play';
    final icon = SwapIcon(playing ? Icons.pause : Icons.play_arrow);
    return large
        ? IconButton.filled(
            tooltip: tooltip,
            iconSize: size,
            icon: icon,
            onPressed: onPressed,
          )
        : IconButton(
            tooltip: tooltip,
            iconSize: size,
            icon: icon,
            onPressed: onPressed,
          );
  }
}

/// Square artwork as large as the space it's given.
class FittedArtwork extends StatelessWidget {
  const FittedArtwork({super.key, required this.url});

  final Uri? url;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Center(
      child: Artwork(
        url: url,
        size: box.maxWidth < box.maxHeight ? box.maxWidth : box.maxHeight,
      ),
    ),
  );
}

/// Back 10 s, play/pause, forward 10 s: the full player's (large) and the
/// side player's. Disabled with nothing loaded ([playback] has no episode).
class TransportButtons extends ConsumerWidget {
  const TransportButtons({
    super.key,
    required this.playback,
    this.large = false,
  });

  final Playback playback;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idle = ref.watch(nowPlayingProvider) == null;
    final iconSize = large ? 36.0 : miniIconSize;
    final gap = SizedBox(width: large ? 16 : 0);
    return Row(
      mainAxisSize: .min,
      mainAxisAlignment: .center,
      children: [
        NudgeIconButton(
          tooltip: 'Back ${rewindInterval.inSeconds} seconds',
          iconSize: iconSize,
          icon: Icons.replay_10,
          direction: AxisDirection.left,
          onPressed: idle ? null : () => seekBy(ref, playback, -rewindInterval),
        ),
        gap,
        if (idle)
          IconButton(
            tooltip: 'Nothing to play',
            iconSize: iconSize,
            icon: const Icon(Icons.play_arrow),
            onPressed: null,
          )
        else
          PlayPauseButton(playback: playback, large: large),
        gap,
        NudgeIconButton(
          tooltip: 'Forward ${fastForwardInterval.inSeconds} seconds',
          iconSize: iconSize,
          icon: Icons.forward_10,
          onPressed: idle
              ? null
              : () => seekBy(ref, playback, fastForwardInterval),
        ),
      ],
    );
  }
}
