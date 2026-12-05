/// The full player: artwork, seek bar, speed, sleep timer, queue and Cast.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../artwork.dart';
import '../common.dart';
import '../layout.dart';
import '../motion.dart';
import '../podcast_colors.dart';
import 'cast_button.dart';
import 'controls.dart';
import 'player_actions.dart';
import 'seek_bar.dart';

/// The space around the artwork in the full player.
const _artworkPadding = 8.0;

/// Full-screen player with seeking, skip and speed controls. Never scrolls:
/// the artwork takes the room left by the controls, above them in portrait,
/// beside them in landscape. Play/pause and the 10 s skips are on the
/// artwork, to give it more room.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, this.sheet});

  /// The position of its sheet, 0 closed to 1 open, when it is not in a
  /// route: the mini player shows it so while it is dragged up.
  final Animation<double>? sheet;

  /// The sheet of the player; a [controller] moves it (see [slideUpRoute]).
  static Route<void> route(
    BuildContext context, {
    AnimationController? controller,
  }) => slideUpRoute(
    context,
    (_) => const NowPlayingColors(child: PlayerScreen()),
    controller: controller,
  );

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  /// The last episode shown: it stays while the player closes at the end.
  NowPlaying? _shown;

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(playbackProvider);
    final nowPlaying = _shown = ref.watch(nowPlayingProvider) ?? _shown;
    final sheet = widget.sheet;
    // In its route, not while dragged up. Nothing left to play: the player
    // and its "Up next" close, back to the screen under them.
    if (sheet == null) {
      ref.listen(nowPlayingProvider, (before, now) {
        if (before == null || now != null) return;
        closeSlideUps(context);
      });
    }
    return Scaffold(
      body: Builder(
        builder: (context) {
          // Never shown: the player opens only with an episode.
          if (nowPlaying == null) return const SizedBox.shrink();
          final artwork = Padding(
            padding: const EdgeInsets.all(_artworkPadding),
            child: _GrowsWithSheet(
              sheet: sheet ?? ModalRoute.of(context)?.animation,
              child: _ArtworkWithControls(
                playback: playback,
                url: nowPlaying.artworkUrl,
              ),
            ),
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
                            mainAxisAlignment: .center,
                            children: [
                              Flexible(child: artwork),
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
                  // The same space above the artwork, under it (to the
                  // titles) and under the controls: [_PlayerControls.gap],
                  // and a third of the free space each.
                  : Padding(
                      padding: const EdgeInsets.only(
                        top: _PlayerControls.gap - _artworkPadding,
                      ),
                      child: Column(
                        mainAxisAlignment: .spaceEvenly,
                        children: [
                          Flexible(child: artwork),
                          controls,
                        ],
                      ),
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

  /// The least space above the artwork, from the artwork to the titles,
  /// and under the last row.
  static const gap = 24.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisSize: .min,
      children: [
        if (withTitles) ...[
          // With the artwork's padding: [_PlayerControls.gap].
          const SizedBox(height: gap - _artworkPadding),
          _Titles(nowPlaying: nowPlaying),
          const SizedBox(height: 12),
        ],
        SeekBar(playback: playback),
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
          null => SizedBox(height: withTitles ? gap : 0),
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

/// The artwork, as large as the space it is given, with play/pause and the
/// 10 s skips on its centre: a little see-through, so the artwork shows
/// under them. A tap on the artwork plays or pauses. The buttons keep their
/// size when the artwork rests in pause.
class _ArtworkWithControls extends ConsumerWidget {
  const _ArtworkWithControls({required this.playback, required this.url});

  final Playback playback;
  final Uri? url;

  /// How much the buttons and their background show: the artwork shows
  /// through the rest. In their colours, not an [Opacity]: that would draw
  /// the buttons once more off screen at each frame of the seek bar.
  static const buttonAlpha = 0.92;
  static const backgroundAlpha = 0.75;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return FittedSquare(
      hug: true,
      builder: (side) => Stack(
        alignment: Alignment.center,
        children: [
          GestureDetector(
            onTap: () => togglePlay(ref, playback),
            child: _RestsInPause(
              child: Artwork(url: url, size: side),
            ),
          ),
          // Scaled down on a small artwork (landscape).
          Padding(
            padding: const EdgeInsets.all(16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: backgroundAlpha),
                  borderRadius: BorderRadius.circular(48),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Theme(
                    // The filled play button, and the skip icons.
                    data: theme.copyWith(
                      colorScheme: colors.copyWith(
                        onSurfaceVariant: colors.onSurfaceVariant.withValues(
                          alpha: buttonAlpha,
                        ),
                        primary: colors.primary.withValues(alpha: buttonAlpha),
                      ),
                    ),
                    child: TransportButtons(playback: playback, large: true),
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

/// The artwork grows from the top of the sheet, under its handle, as the
/// sheet rises: the part of the sheet on screen shows it while the finger
/// drags the mini player up.
class _GrowsWithSheet extends StatelessWidget {
  const _GrowsWithSheet({required this.sheet, required this.child});

  /// 0 closed to 1 open.
  final Animation<double>? sheet;
  final Widget child;

  /// The size of the artwork when the sheet starts to rise.
  static const _from = 0.4;

  @override
  Widget build(BuildContext context) {
    final animation = sheet;
    if (animation == null) return child;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(animation.value.clamp(0, 1));
        return Transform.scale(
          alignment: Alignment.topCenter,
          scale: _from + (1 - _from) * t,
          child: child,
        );
      },
      child: child,
    );
  }
}

/// The artwork at full size while it plays, a little smaller in pause: it
/// springs back when playback starts. One animation at each change, not a
/// loop: the screen does not redraw all the time.
class _RestsInPause extends ConsumerWidget {
  const _RestsInPause({required this.child});

  final Widget child;

  /// The size of the artwork in pause.
  static const paused = 0.88;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(playbackStatusProvider.select((s) => s.playing));
    return AnimatedScale(
      scale: playing ? 1 : paused,
      duration: motionDuration(context, const Duration(milliseconds: 400)),
      curve: playing ? Curves.easeOutBack : Curves.easeOutCubic,
      child: child,
    );
  }
}
