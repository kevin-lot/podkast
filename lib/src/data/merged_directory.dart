import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/podcast.dart';
import 'itunes_search_client.dart';
import 'podcast_index_client.dart';

/// Searches Apple and Podcast Index together.
///
/// Apple ranks by popularity, Podcast Index knows more podcasts (and gives
/// each its feed id and description). So:
/// - results whose title contains what was typed come first, the others
///   after; in each group, Apple's results in Apple's order, then the
///   podcasts only Podcast Index found. Nothing is cut: both lists are
///   kept whole (up to twice `max`), so a show only Podcast Index knows
///   isn't pushed out by Apple's;
/// - a podcast found by both (same Apple id, or same feed URL) is listed
///   once, with Podcast Index's details and Apple's id;
/// - when one of them fails (Apple's rate limit, missing Podcast Index
///   credentials, a network error, …), the other's results are shown
///   alone, as [PartialResults]; only when both fail does the search fail,
///   with Podcast Index's error.
///
/// Trending comes from Podcast Index only.
class MergedDirectory implements PodcastDirectory {
  MergedDirectory({required this._index, required this._apple});

  final PodcastDirectory _index;
  final PodcastSearch _apple;

  @override
  Future<List<Podcast>> trending({int max = 30}) => _index.trending(max: max);

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    final index = _settle(_index.search(term, max: max));
    final apple = _settle(_apple.search(term, max: max));
    final (fromIndex, fromApple) = await (index, apple).wait;
    if (fromIndex.error case final error? when fromApple.error != null) {
      debugPrint('Apple search failed: ${fromApple.error}');
      Error.throwWithStackTrace(error, fromIndex.stackTrace!);
    }
    if (fromApple.error case final error?) {
      debugPrint('Apple search failed: $error');
    }
    final merged = merge(apple: fromApple.podcasts, index: fromIndex.podcasts);
    final typed = term.trim().toLowerCase();
    bool matches(Podcast p) => p.title.toLowerCase().contains(typed);
    final results = [
      ...merged.where(matches),
      ...merged.where((p) => !matches(p)),
    ];
    final partial = fromIndex.error != null || fromApple.error != null;
    return partial ? PartialResults(results) : results;
  }

  /// [apple]'s order, then the rest of [index]; duplicates once, with
  /// [index]'s details.
  @visibleForTesting
  static List<Podcast> merge({
    required List<Podcast> apple,
    required List<Podcast> index,
  }) {
    final byItunesId = {for (final p in index) ?p.itunesId: p};
    final byFeed = {for (final p in index) _feedKey(p.feedUrl): p};
    final used = <Podcast>{};
    final merged = <Podcast>[];
    final seen = <String>{};
    for (final podcast in apple) {
      final match =
          byItunesId[podcast.itunesId] ?? byFeed[_feedKey(podcast.feedUrl)];
      final chosen = match == null ? podcast : match.foundAlsoAs(podcast);
      if (match != null) used.add(match);
      if (seen.add(_feedKey(chosen.feedUrl))) merged.add(chosen);
    }
    for (final podcast in index) {
      if (used.contains(podcast)) continue;
      if (seen.add(_feedKey(podcast.feedUrl))) merged.add(podcast);
    }
    return merged;
  }

  /// The same feed, whatever the scheme, case of the host or trailing slash.
  static String _feedKey(Uri url) {
    final path = url.path.endsWith('/')
        ? url.path.substring(0, url.path.length - 1)
        : url.path;
    final query = url.hasQuery ? '?${url.query}' : '';
    return '${url.host.toLowerCase()}$path$query';
  }

  static Future<_Outcome> _settle(Future<List<Podcast>> search) => search.then(
    (podcasts) => (podcasts: podcasts, error: null, stackTrace: null),
    onError: (Object error, StackTrace stackTrace) =>
        (podcasts: const <Podcast>[], error: error, stackTrace: stackTrace),
  );
}

typedef _Outcome = ({
  List<Podcast> podcasts,
  Object? error,
  StackTrace? stackTrace,
});
