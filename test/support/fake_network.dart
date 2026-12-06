/// Stand-ins for the network: Podcast Index, RSS feeds, chapters files,
/// Apple.
library;

import 'dart:async';
import 'dart:io';

import 'package:podkast/src/data/chapters_file.dart';
import 'package:podkast/src/data/podcast_index_client.dart';
import 'package:podkast/src/data/rss_feed.dart';
import 'package:podkast/src/models/chapter.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/ratings/apple_ratings.dart';

import 'fixtures.dart';

/// Serves [chapters] for every chapters file; records what was asked.
class FakeChaptersFetcher implements ChaptersFileFetcher {
  FakeChaptersFetcher({this.chapters = const []});

  final asked = <Uri>[];
  List<Chapter> chapters;

  /// Fails like a phone offline.
  bool offline = false;

  /// While set, each download waits for it: a slow server.
  Future<void>? slow;

  @override
  Future<List<Chapter>> fetchChapters(Uri url) async {
    asked.add(url);
    await slow;
    if (offline) throw const SocketException('offline');
    return chapters;
  }
}

class FakeDirectory implements PodcastDirectory {
  FakeDirectory({this.error, this.results});

  /// What every search throws, when set.
  final Object? error;

  /// What every search finds; by default, [dartPodcast] for "dart".
  final List<Podcast>? results;

  final searches = <String>[];
  var trendingCalls = 0;

  /// Fails like a phone offline.
  bool offline = false;

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    searches.add(term);
    if (error case final error?) throw error;
    if (results case final results?) return results;
    return term.contains('dart') ? [dartPodcast] : const [];
  }

  @override
  Future<List<Podcast>> trending({int max = 30}) async {
    trendingCalls++;
    if (offline) throw const SocketException('offline');
    return [trendingPodcast, dartPodcast];
  }
}

/// The network side of feeds: serves [feed], and answers 304 when the
/// `ETag` sent matches [etag].
class FakeFeedFetcher implements FeedFetcher {
  FakeFeedFetcher({PodcastFeed? feed, this.etag})
    : feed =
          feed ??
          PodcastFeed(
            episodes: [nullSafetyEpisode, olderEpisode],
            podcast: dartPodcast,
          );

  PodcastFeed feed;
  String? etag;

  /// Fails like a phone offline.
  bool offline = false;

  /// Each request: the URL and the `ETag` sent.
  final requests = <(Uri, String?)>[];

  @override
  Future<FeedFetch> fetchFeed(
    Uri feedUrl, {
    String? etag,
    String? lastModified,
  }) async {
    requests.add((feedUrl, etag));
    if (offline) throw const SocketException('offline');
    if (etag != null && etag == this.etag) return const FeedNotModified();
    return FeedFetched(feed, etag: this.etag);
  }
}

/// Apple ratings by Apple id; records what was asked.
class FakeRatingSource implements AppleRatingSource {
  FakeRatingSource([this.ratings = const {}]);

  final Map<int, AppleRating> ratings;
  final asked = <int>[];

  /// Fails like a phone offline.
  bool fail = false;

  @override
  Future<AppleRating?> ratingFor(int itunesId) async {
    asked.add(itunesId);
    if (fail) throw const SocketException('offline');
    return ratings[itunesId];
  }
}

/// Always answers [id].
class FakeItunesIdLookup implements ItunesIdLookup {
  FakeItunesIdLookup(this.id);

  final int? id;
  final asked = <Podcast>[];

  @override
  Future<int?> itunesIdFor(Podcast podcast) async {
    asked.add(podcast);
    return id;
  }
}
