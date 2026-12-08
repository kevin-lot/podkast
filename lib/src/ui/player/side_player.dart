/// The compact player as a column on the left (landscape).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../layout.dart';
import '../queue_flight.dart';
import 'controls.dart';
import 'player_screen.dart';

/// The compact player as a full-height column (landscape): artwork, titles
/// and controls, with the progress down its right edge.
class SidePlayer extends ConsumerWidget {
  const SidePlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final nowPlaying = ref.watch(nowPlayingProvider);
    final idle = nowPlaying == null;
    return SizedBox(
      width: PlayerDock.sideWidth,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: Row(
          crossAxisAlignment: .stretch,
          children: [
            Expanded(
              child: SafeArea(
                right: false,
                child: _Column(nowPlaying: nowPlaying, playback: playback),
              ),
            ),
            // The full height of the screen, out of the safe area: under
            // the status bar and the gesture bar too.
            if (idle)
              const SizedBox(width: 2)
            else
              const PlaybackProgressBar(axis: Axis.vertical),
          ],
        ),
      ),
    );
  }
}

/// The artwork, the titles and the buttons. A tap opens the full player.
class _Column extends StatelessWidget {
  const _Column({required this.nowPlaying, required this.playback});

  final NowPlaying? nowPlaying;
  final Playback playback;

  @override
  Widget build(BuildContext context) {
    final nowPlaying = this.nowPlaying;
    final idle = nowPlaying == null;
    return InkWell(
      onTap: idle
          ? null
          : () => Navigator.of(context).push(PlayerScreen.route(context)),
      child: Padding(
        // As much room below the controls as above the art,
        // so the controls stay clear of the gesture bar.
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: .stretch,
          mainAxisAlignment: .center,
          children: [
            Flexible(
              child: FlightTarget(
                child: FittedArtwork(url: nowPlaying?.artworkUrl),
              ),
            ),
            const SizedBox(height: 12),
            if (idle)
              const IdleTitles()
            else
              NowPlayingTitles(nowPlaying: nowPlaying, playback: playback),
            const SizedBox(height: 10),
            TransportButtons(playback: playback),
          ],
        ),
      ),
    );
  }
}
