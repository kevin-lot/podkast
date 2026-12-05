/// The "Up next" queue sheet.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../artwork.dart';
import '../common.dart';
import '../motion.dart';
import '../podcast_colors.dart';

/// The "up next" queue: drag to reorder, remove with each row's button.
///
/// In the colours of the podcast playing (bar, "Now playing"), and each
/// queued episode in its own podcast's (a strip on the left, its buttons):
/// episodes of one podcast stand out together.
///
/// An episode added while it is open unfolds into its place; one removed
/// with its button folds away first (see [_QueueRow]).
class QueueScreen extends ConsumerStatefulWidget {
  const QueueScreen({super.key});

  static Route<void> route(BuildContext context) => slideUpRoute(
    context,
    (_) => const NowPlayingColors(child: QueueScreen()),
  );

  @override
  ConsumerState<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends ConsumerState<QueueScreen> {
  /// The rows of the last build; null before the first one, whose rows are
  /// there from the start.
  Set<Key>? _shown;

  static Key _keyOf(NowPlaying item) =>
      ValueKey('${item.podcast.feedUrl}#${item.episode.guid}');

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(playbackProvider);
    final queue = ref.watch(upNextProvider);
    final before = _shown;
    _shown = {for (final item in queue) _keyOf(item)};
    // No title bar: the sheet's handle is on top, and the headings of the
    // list say what is under them.
    return Scaffold(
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
                final key = _keyOf(item);
                return _QueueRow(
                  key: key,
                  unfolds: before != null && !before.contains(key),
                  // Its place when it has folded: the queue may have moved.
                  onRemove: () async {
                    final now = ref.read(upNextProvider).indexOf(item);
                    if (now >= 0) await playback.removeFromQueue(now);
                  },
                  builder: (remove) => Column(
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
                                  onPressed: remove,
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
                  ),
                );
              },
            ),
    );
  }
}

/// The episode playing, above the queue: tapping a queued one swaps them.
/// Then the "Up next" heading, with the button that clears the queue.
class _NowPlayingHeader extends ConsumerWidget {
  const _NowPlayingHeader({required this.playback});

  final Playback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(nowPlayingProvider);
    final heading = Theme.of(context).textTheme.titleMedium;
    return Column(
      crossAxisAlignment: .start,
      children: [
        if (current != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text('Now playing', style: heading),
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
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Expanded(child: Text('Up next', style: heading)),
              TextButton(
                onPressed: playback.clearQueue,
                child: const Text('Clear'),
              ),
            ],
          ),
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

/// A row of the queue that unfolds when [unfolds] (an episode just added),
/// and folds away before [onRemove] when its remove button is pressed.
class _QueueRow extends StatefulWidget {
  const _QueueRow({
    super.key,
    required this.unfolds,
    required this.onRemove,
    required this.builder,
  });

  final bool unfolds;
  final Future<void> Function() onRemove;

  /// The row, given the action of its remove button.
  final Widget Function(VoidCallback remove) builder;

  static const duration = Duration(milliseconds: 250);

  @override
  State<_QueueRow> createState() => _QueueRowState();
}

class _QueueRowState extends State<_QueueRow>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    value: widget.unfolds ? 0 : 1,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  var _removing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = motionDuration(context, _QueueRow.duration);
    if (_controller.isDismissed && !_removing) _controller.forward();
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    if (_removing) return;
    _removing = true;
    await _controller.reverse();
    await widget.onRemove();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _curve,
    child: FadeTransition(opacity: _curve, child: widget.builder(_remove)),
  );
}
