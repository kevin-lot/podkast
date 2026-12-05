/// One episode row: badges, progress, play button and menu.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../db/database.dart' show DownloadStatus;
import '../../library/downloads.dart';
import '../../models/episode.dart';
import '../../models/podcast.dart';
import '../../playback/listening_history.dart';
import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../artwork.dart';
import '../formatting.dart';
import '../motion.dart';
import '../podcast_colors.dart';
import '../progress_play_button.dart';
import 'episode_menu.dart';

/// How faded the rows of played episodes are.
const playedOpacity = 0.45;

/// How a row behaves while episodes are being selected (see
/// `PodcastScreen`): a tap selects or unselects it, instead of playing; a
/// long press selects every episode from the one touched last to it.
typedef EpisodeSelection = ({
  bool selected,
  VoidCallback onToggle,
  VoidCallback onRange,
});

class EpisodeTile extends ConsumerWidget {
  const EpisodeTile({
    super.key,
    required this.episode,
    required this.podcast,
    required this.readOnly,
    this.selection,
    this.onLongPress,
    this.showPodcast = false,
  });

  final Episode episode;
  final Podcast podcast;
  final bool readOnly;

  /// Set while selecting: the play button and menu give way to a check.
  final EpisodeSelection? selection;

  /// Starts selecting, with this episode.
  final VoidCallback? onLongPress;

  /// In lists across podcasts: its podcast's artwork and title too.
  final bool showPodcast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final canDownload = !episode.audioUrl.isScheme('file');
    final item = NowPlaying(episode: episode, podcast: podcast);
    // Only what this row shows: it rebuilds when one of these changes.
    final queuedAt = ref.watch(
      upNextProvider.select((queue) => queue.indexOf(item) + 1),
    );
    final download = canDownload
        ? ref.watch(downloadInfoProvider(podcast, episode))
        : null;
    final isCurrent = ref.watch(
      nowPlayingProvider.select((current) => current?.episode == episode),
    );
    final playing =
        isCurrent &&
        ref.watch(playbackStatusProvider.select((status) => status.playing));
    final progress = ref.watch(episodeProgressProvider(podcast, episode));
    final enabled = !readOnly;
    final finished = progress?.isFinished ?? false;
    final inProgress = !finished && progress?.resumePosition != null;
    final left = inProgress ? _remaining(progress!) : null;

    final meta = [
      if (showPodcast) podcast.title,
      if (episode.publishedAt case final date?) formatDate(date),
      if (finished)
        'Played'
      else if (left != null)
        '${formatDuration(left)} left'
      // The duration measured by the player beats the one from tags.
      else if ((progress?.duration ?? episode.duration) case final duration?)
        formatDuration(duration),
    ].join(' · ');

    final selection = this.selection;
    final colors = Theme.of(context).colorScheme;
    final tile = ListTile(
      selected: selection?.selected ?? isCurrent,
      selectedTileColor: selection == null
          ? null
          : colors.secondaryContainer.withValues(alpha: 0.6),
      leading: switch (selection) {
        // Pops in when selection starts, then the check swaps with a
        // bounce at each tap.
        final selection? => PopIn(
          child: SwapIcon(
            selection.selected
                ? Icons.check_circle
                : Icons.radio_button_unchecked,
            color: selection.selected ? colors.primary : null,
          ),
        ),
        null when showPodcast => Artwork(
          url: podcast.artworkUrl,
          size: 40,
          fallbackTitle: podcast.title,
        ),
        null => null,
      },
      title: Text(episode.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      // Badges inline with the date and duration: on a narrow row the
      // line wraps, it never drops the duration.
      subtitle: Text.rich(
        TextSpan(
          children: [
            if (queuedAt > 0) _badge(_QueuedBadge(position: queuedAt)),
            if (download != null) _badge(DownloadBadge(download: download)),
            TextSpan(text: meta),
          ],
        ),
      ),
      trailing: !enabled || selection != null
          ? null
          : Row(
              mainAxisSize: .min,
              children: [
                IconButton(
                  tooltip: playing
                      ? 'Pause'
                      : inProgress
                      ? 'Resume'
                      : 'Play',
                  iconSize: 36,
                  // Saved progress: recorded when playback starts,
                  // then every 5 s while playing.
                  icon: ProgressPlayIcon(
                    fraction: finished ? 1 : progress?.fraction ?? 0,
                    // As on the podcast's tile: started, or not played.
                    color: finished
                        ? null
                        : inProgress
                        ? colors.started
                        : colors.unplayed,
                    icon: playing
                        ? Icons.pause
                        : finished
                        ? Icons.check
                        : Icons.play_arrow,
                  ),
                  onPressed: playing
                      ? playback.pause
                      : () => playback.playEpisode(episode, podcast),
                ),
                EpisodeMenu(
                  episode: episode,
                  podcast: podcast,
                  download: download,
                  canDownload: canDownload,
                ),
              ],
            ),
      onTap: switch (selection) {
        final selection? => selection.onToggle,
        null when enabled => () => playback.playEpisode(episode, podcast),
        null => null,
      },
      onLongPress: selection?.onRange ?? onLongPress,
    );
    // The row's own surface: a ListTile paints its background (and its
    // splash) on the nearest Material, the page's, under the list; there
    // it wouldn't stretch with the row when the list is pulled past an end.
    final row = Material(type: MaterialType.transparency, child: tile);
    // Played: the whole row fades, text and buttons, so it stands out
    // (buttons still work). Not while it's the episode in the player.
    return finished && !isCurrent && selection == null
        ? Opacity(opacity: playedOpacity, child: row)
        : row;
  }

  static InlineSpan _badge(Widget badge) => WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Padding(padding: const EdgeInsets.only(right: 6), child: badge),
  );

  Duration? _remaining(EpisodeProgress progress) {
    final total = progress.duration ?? episode.duration;
    if (total == null) return null;
    final left = total - progress.position;
    return left.isNegative ? Duration.zero : left;
  }
}

/// Marks an episode waiting in the queue, with its place in line.
class _QueuedBadge extends StatelessWidget {
  const _QueuedBadge({required this.position});

  final int position;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: 'In queue (#$position)',
      child: Row(
        mainAxisSize: .min,
        children: [
          Icon(Icons.queue_music, size: 16, color: color),
          const SizedBox(width: 2),
          Text(
            '$position',
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// The state of an episode's download. When it ends, the ring closes, then
/// gives way to the check, which pops in with a bounce.
class DownloadBadge extends StatefulWidget {
  const DownloadBadge({super.key, required this.download});

  final DownloadInfo download;

  @override
  State<DownloadBadge> createState() => _DownloadBadgeState();
}

class _DownloadBadgeState extends State<DownloadBadge>
    with SingleTickerProviderStateMixin {
  /// The end of a download: the ring closes, then bursts out while the
  /// check pops in. Not a fade: on a badge this small, a fade does not show.
  late final _end = AnimationController(
    vsync: this,
    duration: ProgressRing.glide + _burst,
  );

  static const _burst = Duration(milliseconds: 500);

  /// The part of [_end] where the ring closes, before the burst.
  static final _closes =
      ProgressRing.glide.inMilliseconds /
      (ProgressRing.glide + _burst).inMilliseconds;

  @override
  void didUpdateWidget(DownloadBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ended =
        oldWidget.download.status == DownloadStatus.downloading &&
        widget.download.status == DownloadStatus.done;
    if (!ended || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      return;
    }
    _end.forward(from: 0);
  }

  @override
  void dispose() {
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _end,
    builder: (context, _) {
      final status = widget.download.status;
      final ending = _end.isAnimating;
      final burst = ending
          ? ((_end.value - _closes) / (1 - _closes)).clamp(0.0, 1.0)
          : 0.0;
      final ring = status == DownloadStatus.downloading || ending;
      final icon = ending
          ? (burst > 0 ? _done(context) : null)
          : _icon(context);
      // Keys: the ring keeps its state (where it glides from) as the check
      // comes in.
      return Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (ring)
            Opacity(
              key: const ValueKey('ring'),
              opacity: 1 - burst,
              child: Transform.scale(
                scale: 1 + 0.8 * Curves.easeOut.transform(burst),
                child: _ring(context, closed: ending),
              ),
            ),
          if (icon != null)
            Transform.scale(
              key: const ValueKey('icon'),
              scale: ending ? Curves.elasticOut.transform(burst) : 1,
              child: icon,
            ),
        ],
      );
    },
  );

  Widget _done(BuildContext context) => Icon(
    Icons.download_done,
    size: 16,
    color: Theme.of(context).colorScheme.primary,
    semanticLabel: 'Downloaded',
  );

  /// The play button's ring, small: fills as the file arrives (the stock
  /// "downloading" icon has a dashed circle of its own).
  Widget _ring(BuildContext context, {required bool closed}) {
    final download = widget.download;
    return Tooltip(
      message: switch (download.progress) {
        final p? => 'Downloading · ${(p * 100).round()} %',
        null => 'Downloading',
      },
      child: ProgressRing(
        fraction: closed ? 1 : download.progress ?? 0,
        size: 18,
        strokeWidth: 2,
        child: Icon(
          Icons.arrow_downward,
          size: 11,
          color: Theme.of(context).colorScheme.primary,
          semanticLabel: 'Downloading',
        ),
      ),
    );
  }

  /// The icon beside the ring, or in its place: none while downloading.
  Widget? _icon(BuildContext context) => switch (widget.download.status) {
    DownloadStatus.done => _done(context),
    DownloadStatus.downloading => null,
    DownloadStatus.failed => Icon(
      Icons.error_outline,
      size: 16,
      color: Theme.of(context).colorScheme.error,
      semanticLabel: 'Download failed',
    ),
  };
}
