/// The full player: artwork, seek bar, speed, sleep timer, queue and Cast.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../common.dart';
import '../layout.dart';
import '../podcast_colors.dart';
import 'cast_button.dart';
import 'controls.dart';
import 'player_actions.dart';
import 'seek_bar.dart';

/// Full-screen player with seeking, skip and speed controls. Never scrolls:
/// the artwork takes the room left by the controls, above them in portrait,
/// beside them in landscape.
class PlayerScreen extends ConsumerWidget {
  const PlayerScreen({super.key});

  static Route<void> route(BuildContext context) => slideUpRoute(
    context,
    (_) => const NowPlayingColors(child: PlayerScreen()),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final nowPlaying = ref.watch(nowPlayingProvider);
    return Scaffold(
      body: Builder(
        builder: (context) {
          if (nowPlaying == null) {
            return const Center(child: Text('Nothing playing'));
          }
          final artwork = Padding(
            padding: const EdgeInsets.all(8),
            child: FittedArtwork(url: nowPlaying.artworkUrl),
          );
          final side = PlayerDock.of(context) == PlayerDock.side;
          final controls = _PlayerControls(
            playback: playback,
            nowPlaying: nowPlaying,
            withTitles: !side,
          );
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: side
                  ? Row(
                      children: [
                        // The titles under the artwork, the controls alone
                        // on the right.
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(child: artwork),
                              _Titles(nowPlaying: nowPlaying, compact: true),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        // Scaled down rather than scrolled on a very low
                        // screen.
                        Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(width: 360, child: controls),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: artwork),
                        controls,
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}

/// The episode and podcast titles; [compact] under the artwork
/// (landscape): one line each.
class _Titles extends StatelessWidget {
  const _Titles({required this.nowPlaying, this.compact = false});

  final NowPlaying nowPlaying;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: .min,
      children: [
        Text(
          nowPlaying.episode.title,
          textAlign: .center,
          maxLines: compact ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: compact ? text.titleMedium : text.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          nowPlaying.podcast.title,
          textAlign: .center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodyMedium,
        ),
      ],
    );
  }
}

/// Seek bar and buttons of the full player, under the [_Titles] unless
/// [withTitles] is false (landscape: they're under the artwork).
class _PlayerControls extends ConsumerWidget {
  const _PlayerControls({
    required this.playback,
    required this.nowPlaying,
    this.withTitles = true,
  });

  final Playback playback;
  final NowPlaying nowPlaying;
  final bool withTitles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisSize: .min,
      children: [
        if (withTitles) ...[
          const SizedBox(height: 8),
          _Titles(nowPlaying: nowPlaying),
          const SizedBox(height: 12),
        ],
        SeekBar(playback: playback),
        TransportButtons(playback: playback, large: true),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: .spaceEvenly,
          children: [
            SpeedButton(playback: playback),
            BoostButton(playback: playback),
            SleepTimerButton(playback: playback),
            QueueButton(playback: playback),
            CastButton(playback: playback, nowPlaying: nowPlaying),
          ],
        ),
        switch (ref.watch(playbackStatusProvider.select((s) => s.error))) {
          null => SizedBox(height: withTitles ? 16 : 0),
          final error => Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              error,
              textAlign: .center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        },
      ],
    );
  }
}
