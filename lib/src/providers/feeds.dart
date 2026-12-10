/// What the podcast pages and Find podcasts show, as providers: live data
/// from the database, and the state of the last refresh.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/rss_feed.dart';
import '../library/podcast_stats.dart';
import '../models/episode.dart';
import '../models/podcast.dart';
import '../ratings/apple_ratings.dart';
import 'services.dart';

part 'feeds.g.dart';

/// The Apple Podcasts rating of an online podcast, or null.
@riverpod
Future<AppleRating?> appleRating(Ref ref, Podcast podcast) =>
    ref.watch(ratingsProvider).ratingFor(podcast);

/// The latest episodes of the subscriptions, newest first, live.
@riverpod
Stream<List<({Podcast podcast, Episode episode})>> latestEpisodes(Ref ref) =>
    ref.watch(feedsProvider).watchLatest();

/// Started and unplayed episodes, by podcast (online and on the device),
/// live: the line under each tile.
@riverpod
Stream<Map<Uri, ListeningCounts>> listeningCounts(Ref ref) =>
    ref.watch(feedsProvider).watchCounts();

/// A podcast and its episodes, live. Null while never read.
@riverpod
Stream<PodcastFeed?> podcastFeed(Ref ref, Podcast podcast) =>
    ref.watch(episodeSourceProvider(podcast.feedUrl)).watch(podcast);

/// The listening summary of a podcast, live.
@riverpod
Stream<PodcastStats> podcastStats(Ref ref, Podcast podcast) =>
    ref.watch(episodeSourceProvider(podcast.feedUrl)).watchStats(podcast);

/// Podcast Index results for [query] (3 letters or more).
@riverpod
Future<List<Podcast>> searchResults(Ref ref, String query) =>
    ref.watch(directoryProvider).search(query);

/// Podcast Index's "Trending", stored: live, null while never fetched.
@riverpod
Stream<List<Podcast>?> trendingPodcasts(Ref ref) =>
    ref.watch(trendingProvider).watch();

/// The last refresh of a podcast's episodes: null before any, loading,
/// done, or failed (e.g. offline: what's shown may be old).
@riverpod
class FeedRefresh extends _$FeedRefresh {
  /// The number of refreshes started: only the newest one gives the result.
  var _started = 0;

  @override
  AsyncValue<void>? build(Podcast podcast) => null;

  /// Reads the episodes again; without [force], only when stale.
  Future<void> refresh({bool force = true}) async {
    final run = ++_started;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref
          .read(episodeSourceProvider(podcast.feedUrl))
          .refresh(podcast, force: force),
    );
    // The page can close during the refresh: then nobody reads the result.
    if (ref.mounted && run == _started) state = result;
  }
}

/// The last refresh of "Trending" (see [FeedRefresh]).
@riverpod
class TrendingRefresh extends _$TrendingRefresh {
  var _started = 0;

  @override
  AsyncValue<void>? build() => null;

  Future<void> refresh({bool force = true}) async {
    final run = ++_started;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref.read(trendingProvider).refresh(force: force),
    );
    if (ref.mounted && run == _started) state = result;
  }
}
