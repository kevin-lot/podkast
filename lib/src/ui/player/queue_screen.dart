/// The "Up next" queue sheet.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../artwork.dart';
import '../common.dart';
import '../podcast_colors.dart';

/// The "up next" queue: drag to reorder, remove with each row's button.
///
/// In the colours of the podcast playing (bar, "Now playing"), and each
/// queued episode in its own podcast's (a strip on the left, its buttons):
/// episodes of one podcast stand out together.
class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});

  static Route<void> route(BuildContext context) => slideUpRoute(
    context,
    (_) => const NowPlayingColors(child: QueueScreen()),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final queue = ref.watch(upNextProvider);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Up next'),
        actions: [
          if (queue.isNotEmpty)
            TextButton(
              onPressed: playback.clearQueue,
              child: const Text('Clear'),
            ),
        ],
      ),
      body: queue.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Nothing queued.\n\nUse “Play next” in an episode’s menu, '
                  'then reorder here: queued episodes play one after '
                  'another.',
                  textAlign: .center,
                ),
              ),
            )
          : ReorderableListView.builder(
              header: _NowPlayingHeader(playback: playback),
              itemCount: queue.length,
              // Indexes already adjusted for the removed item.
              onReorderItem: playback.moveInQueue,
              itemBuilder: (context, index) {
                final item = queue[index];
                return Column(
                  key: ValueKey('${item.podcast.feedUrl}#${item.episode.guid}'),
                  mainAxisSize: .min,
                  children: [
                    PodcastColors(
                      podcast: item.podcast,
                      child: _PodcastStrip(
                        child: ListTile(
                          leading: Artwork(url: item.artworkUrl, size: 48),
                          title: Text(
                            item.episode.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            item.podcast.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          // Plays it now; the current episode goes first in
                          // line.
                          onTap: () => playback.playFromQueue(index),
                          trailing: Row(
                            mainAxisSize: .min,
                            children: [
                              IconButton(
                                tooltip: 'Remove from queue',
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () =>
                                    playback.removeFromQueue(index),
                              ),
                              ReorderableDragStartListener(
                                index: index,
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(Icons.drag_handle),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Same separators as the episode lists.
                    if (index < queue.length - 1) const ListDivider(),
                  ],
                );
              },
            ),
    );
  }
}

/// The episode playing, above the queue: tapping a queued one swaps them.
class _NowPlayingHeader extends ConsumerWidget {
  const _NowPlayingHeader({required this.playback});

  final Playback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(nowPlayingProvider);
    if (current == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: .start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text('Now playing', style: text.labelLarge),
        ),
        _PodcastStrip(
          child: ListTile(
            leading: Artwork(url: current.artworkUrl, size: 48),
            title: Text(
              current.episode.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              current.podcast.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text('Up next', style: text.labelLarge),
        ),
      ],
    );
  }
}

/// A row in its podcast's colours (from the [Theme] above it): a strip on
/// the left, and its icons.
class _PodcastStrip extends StatelessWidget {
  const _PodcastStrip({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return DecoratedBox(
      key: const ValueKey('podcast-strip'),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: primary, width: 4)),
      ),
      child: ListTileTheme.merge(iconColor: primary, child: child),
    );
  }
}
