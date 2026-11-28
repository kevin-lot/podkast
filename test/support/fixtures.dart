/// Podcasts and episodes the tests share, and matchers for feeds.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart' show Matcher, predicate;
import 'package:podkast/src/data/rss_feed.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';

final trendingPodcast = Podcast(
  title: 'Trending Show',
  author: 'Alice',
  feedUrl: Uri.parse('https://example.com/trending.xml'),
);

final dartPodcast = Podcast(
  title: 'Dart Weekly',
  author: 'Bob',
  feedUrl: Uri.parse('https://example.com/dart.xml'),
);

final nullSafetyEpisode = Episode(
  guid: '1',
  title: 'Null safety deep dive',
  audioUrl: Uri.parse('https://example.com/1.mp3'),
  publishedAt: DateTime.utc(2026, 11, 20, 12),
  duration: const Duration(minutes: 42),
);

final olderEpisode = Episode(
  guid: '0',
  title: 'Records and patterns',
  audioUrl: Uri.parse('https://example.com/0.mp3'),
  publishedAt: DateTime.utc(2026, 11, 13, 12),
  duration: const Duration(minutes: 38),
);

/// Local show used by the On device tab tests.
final localShow = localShowIn('/music/Podcasts');

/// [localShow], as found in [folder].
PodcastFeed localShowIn(String folder) {
  final dir = '$folder/Archive Talk';
  return PodcastFeed(
    podcast: Podcast(
      title: 'Archive Talk',
      author: 'Jane Doe',
      feedUrl: Uri.directory(dir),
    ),
    episodes: [
      Episode(
        guid: '$dir/ep2.mp3',
        title: 'Old episode 2',
        audioUrl: Uri.file('$dir/ep2.mp3'),
        duration: const Duration(minutes: 55),
      ),
    ],
  );
}

/// A feed with the same podcast and episodes (feeds have no `==`).
Matcher sameFeed(PodcastFeed expected) => predicate<PodcastFeed?>(
  (feed) =>
      feed != null &&
      feed.podcast == expected.podcast &&
      listEquals(feed.episodes, expected.episodes),
  'the feed of ${expected.podcast.title}',
);

Matcher sameFeeds(List<PodcastFeed> expected) => predicate<List<PodcastFeed>?>(
  (feeds) =>
      feeds != null &&
      feeds.length == expected.length &&
      [
        for (final (i, feed) in feeds.indexed)
          sameFeed(expected[i]).matches(feed, {}),
      ].every((same) => same),
  'the feeds of ${[for (final f in expected) f.podcast.title]}',
);
