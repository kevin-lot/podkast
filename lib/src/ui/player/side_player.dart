/// The compact player as a column on the left (landscape).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/services.dart';
import '../../providers/state.dart';
import '../layout.dart';
import '../queue_flight.dart';
import 'controls.dart';
import 'player_screen.dart';

/// The compact player as a full-height column (landscape): artwork, titles,
/// progress and controls. Tap it to open the full player.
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
        child: SafeArea(
          right: false,
          child: InkWell(
            onTap: idle
                ? null
                : () => Navigator.of(context).push(PlayerScreen.route(context)),
            child: Padding(
              // As much room below the controls as above the artwork, and
              // the whole centred: the controls stay clear of the bottom
              // edge (gesture bar) when the artwork is bounded by width.
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                mainAxisAlignment: .center,
                crossAxisAlignment: .stretch,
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
                    NowPlayingTitles(
                      nowPlaying: nowPlaying,
                      playback: playback,
                    ),
                  const SizedBox(height: 8),
                  if (idle)
                    const SizedBox(height: 2)
                  else
                    PlaybackProgressBar(playback: playback),
                  TransportButtons(playback: playback),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
