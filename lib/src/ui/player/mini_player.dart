/// The compact player bar under each screen (portrait).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/services.dart';
import '../../providers/state.dart';
import '../artwork.dart';
import 'controls.dart';
import 'player_screen.dart';

/// Compact player docked at the bottom of a screen, always shown.
///
/// Tap it or swipe it up to open the full player. With nothing loaded, it
/// says so, with its controls disabled.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  /// Upward fling speed (logical px/s) that opens the full player.
  static const _openVelocity = 250.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final nowPlaying = ref.watch(nowPlayingProvider);
    final colors = Theme.of(context).colorScheme;
    final idle = nowPlaying == null;
    void open() => Navigator.of(context).push(PlayerScreen.route(context));

    return Material(
      color: colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: GestureDetector(
          // Swipe up to open, like a sheet.
          onVerticalDragEnd: idle
              ? null
              : (details) {
                  if ((details.primaryVelocity ?? 0) < -_openVelocity) {
                    open();
                  }
                },
          child: InkWell(
            onTap: idle ? null : open,
            child: Column(
              mainAxisSize: .min,
              children: [
                if (idle)
                  // Same height as the progress bar.
                  const SizedBox(height: 2)
                else
                  PlaybackProgressBar(playback: playback),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Row(
                    children: [
                      Artwork(url: nowPlaying?.artworkUrl, size: 56),
                      const SizedBox(width: 12),
                      Expanded(
                        child: idle
                            ? const IdleTitles()
                            : NowPlayingTitles(
                                nowPlaying: nowPlaying,
                                playback: playback,
                              ),
                      ),
                      TransportButtons(playback: playback),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
