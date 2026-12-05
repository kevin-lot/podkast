/// A podcast’s page: header, then its episodes.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/episode.dart';
import '../../models/podcast.dart';
import '../../providers/feeds.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../artwork.dart';
import '../common.dart';
import '../formatting.dart';
import '../motion.dart';
import '../player/player_frame.dart';
import '../podcast_colors.dart';
import '../spinning_refresh.dart';
import 'episode_tile.dart';
import 'feed_sources.dart';
import 'podcast_header.dart';
import 'podcast_stats.dart';
import 'save_to_device.dart';
import 'selection_bar.dart';

/// A podcast's details and episode list, loaded from its RSS feed.
///
/// Opened from "Find podcasts", it's [readOnly]: the episodes are listed for
/// information only (no play, queue or download), subscribed or not. Opened
/// from the podcast list, every action is available, even after
/// unsubscribing from this page.
///
/// A long press on an episode starts selecting (not when [readOnly]): taps
/// then select or unselect, and the bar acts on the selection (download,
/// mark as played or unplayed), then selecting ends. Back, or the cross,
/// ends it too.
class PodcastScreen extends ConsumerStatefulWidget {
  const PodcastScreen({
    super.key,
    required this.podcast,
    this.readOnly = false,
  });

  final Podcast podcast;
  final bool readOnly;

  @override
  ConsumerState<PodcastScreen> createState() => _PodcastScreenState();
}

class _PodcastScreenState extends ConsumerState<PodcastScreen> {
  FeedRefresh get _refresher =>
      ref.read(feedRefreshProvider(widget.podcast).notifier);

  /// Marks the podcast's episodes as seen (no longer new): read in
  /// [initState], as [dispose] can't use `ref`.
  late final Future<void> Function() _markSeen;

  @override
  void initState() {
    super.initState();
    final feeds = ref.read(feedsProvider);
    final url = widget.podcast.feedUrl;
    _markSeen = url.isScheme('file') ? () async {} : () => feeds.markSeen(url);
    // Stale (or never read): read the feed again, in the background. After
    // the first frame: a provider can't change while widgets build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresher.refresh(force: false);
      unawaited(_markSeen());
    });
  }

  @override
  void dispose() {
    // Episodes that arrived while the page was open were seen too.
    unawaited(_markSeen());
    super.dispose();
  }

  /// The selected episodes; null when not selecting.
  Set<Episode>? _selection;

  /// The episode touched last while selecting: where a range starts.
  Episode? _anchor;

  void _select(Episode episode) => setState(() {
    _anchor = episode;
    final selection = {...?_selection};
    if (!selection.remove(episode)) selection.add(episode);
    // Nothing left selected: back to the plain list.
    _selection = selection.isEmpty ? null : selection;
  });

  /// Selects [listed] from the anchor to [episode], both included: the
  /// episodes as shown, played ones left out while they're hidden.
  void _selectRange(List<Episode> listed, Episode episode) => setState(() {
    final from = listed.indexOf(_anchor ?? episode);
    final to = listed.indexOf(episode);
    _anchor = episode;
    // The anchor no longer shown (played, now hidden): this one only.
    final start = from < 0 ? to : from;
    final (first, last) = start <= to ? (start, to) : (to, start);
    _selection = {...?_selection, ...listed.sublist(first, last + 1)};
  });

  void _endSelection() => setState(() {
    _selection = null;
    _anchor = null;
  });

  /// After a failure with nothing to show: watch again, and refresh.
  void _retry() {
    ref.invalidate(podcastFeedProvider(widget.podcast));
    _refresher.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final feedValue = ref.watch(podcastFeedProvider(widget.podcast));
    final refreshFailed =
        ref.watch(feedRefreshProvider(widget.podcast))?.hasError ?? false;
    final feed = feedValue.value;
    final podcast = _merge(feed?.podcast, widget.podcast);
    final failed = feedValue.hasError || refreshFailed;

    final selection = _selection;
    final all = feed?.episodes ?? const <Episode>[];
    final hidePlayed = ref.watch(hidePlayedProvider);
    final played = ref.watch(playedEpisodesProvider(podcast));
    final playedCount = all.where((e) => played.contains(e.guid)).length;
    final items = hidePlayed
        ? [
            for (final e in all)
              if (!played.contains(e.guid)) e,
          ]
        : all;
    // The colours of the podcast's tile.
    final look = widget.podcast.artworkUrl == null ? podcast : widget.podcast;

    return PlayerFrame(
      builder: (context, bottomBar) => PopScope(
        // Back ends selecting first.
        canPop: selection == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _endSelection();
        },
        child: Scaffold(
          appBar: SwitchingAppBar(
            child: selection == null
                ? AppBar(
                    key: const ValueKey('podcast-bar'),
                    title: Text(widget.podcast.title),
                    actions: [
                      // A copy to keep, for online podcasts.
                      if (canSaveToFolder &&
                          feed != null &&
                          all.isNotEmpty &&
                          !podcast.feedUrl.isScheme('file'))
                        IconButton(
                          icon: const Icon(Icons.save_alt),
                          tooltip: 'Save to computer',
                          onPressed: () =>
                              saveToDevice(context, ref, podcast, all),
                        ),
                    ],
                  )
                : SelectionBar(
                    key: const ValueKey('selection-bar'),
                    selected: selection,
                    podcast: podcast,
                    inOrder: items,
                    onDone: _endSelection,
                  ),
          ),
          bottomNavigationBar: bottomBar,
          body: Builder(
            builder: (context) {
              final Widget episodes;
              if (feed == null && failed) {
                episodes = SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: .min,
                      children: [
                        const Text('Could not load episodes.'),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: _retry,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              } else if (feed == null) {
                // Never read yet: the first refresh is on its way.
                episodes = const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                );
              } else if (feed.episodes.isEmpty) {
                episodes = const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text('No episodes yet.')),
                );
              } else if (items.isEmpty) {
                episodes = SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: .min,
                      children: [
                        const Text('Every episode is played.'),
                        TextButton(
                          onPressed: ref
                              .read(hidePlayedProvider.notifier)
                              .toggle,
                          child: Text('Show $playedCount played'),
                        ),
                      ],
                    ),
                  ),
                );
              } else {
                episodes = SliverList.separated(
                  itemCount: items.length,
                  itemBuilder: (_, i) => Entrance(
                    index: i,
                    child: EpisodeTile(
                      episode: items[i],
                      podcast: podcast,
                      readOnly: widget.readOnly,
                      selection: selection == null
                          ? null
                          : (
                              selected: selection.contains(items[i]),
                              onToggle: () => _select(items[i]),
                              onRange: () => _selectRange(items, items[i]),
                            ),
                      onLongPress: widget.readOnly
                          ? null
                          : () => _select(items[i]),
                    ),
                  ),
                  separatorBuilder: (_, _) => const ListDivider(),
                );
              }

              return SpinningRefresh(
                mark: Artwork(
                  url: podcast.artworkUrl,
                  size: SpinningRefresh.size,
                  fallbackTitle: podcast.title,
                ),
                onRefresh: _refresher.refresh,
                child: PodcastColors(
                  podcast: look,
                  child: EntranceStagger(
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: PodcastHeader(podcast: podcast),
                        ),
                        // Online podcasts only: a local folder is on the phone.
                        if (feed != null && !podcast.feedUrl.isScheme('file'))
                          SliverToBoxAdapter(
                            child: FeedSources(
                              feedUrl: podcast.feedUrl,
                              episodes: all,
                            ),
                          ),
                        if (feed != null && feed.episodes.isNotEmpty)
                          SliverToBoxAdapter(
                            child: PodcastStatsCard(podcast: podcast),
                          ),
                        SliverToBoxAdapter(
                          child: ArchiveBanner(podcast: podcast),
                        ),
                        if (refreshFailed && feed?.cachedAt != null)
                          SliverToBoxAdapter(
                            child: _OfflineBanner(savedAt: feed!.cachedAt!),
                          ),
                        if (widget.readOnly)
                          const SliverToBoxAdapter(child: _ReadOnlyHint()),
                        episodes,
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The feed's details, completed with what the directory knew (artwork,
/// Podcast Index id) when the feed lacks them.
Podcast _merge(Podcast? fromFeed, Podcast known) {
  if (fromFeed == null) return known;
  return Podcast(
    title: fromFeed.title,
    feedUrl: known.feedUrl,
    id: known.id,
    itunesId: known.itunesId,
    author: fromFeed.author ?? known.author,
    description: fromFeed.description ?? known.description,
    artworkUrl: fromFeed.artworkUrl ?? known.artworkUrl,
    link: fromFeed.link ?? known.link,
  );
}

/// In the read-only page (from "Find podcasts"): where to act on episodes.
class _ReadOnlyHint extends StatelessWidget {
  const _ReadOnlyHint();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Text(
      'Subscribe, then open it from your podcasts to play or download episodes.',
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.savedAt});

  final DateTime savedAt;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off, color: colors.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Offline · episodes as of ${formatDate(savedAt)}. '
              'Downloaded ones play without network.',
              style: TextStyle(color: colors.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
