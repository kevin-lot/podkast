/// Podcasts and episodes the tests share, and matchers for feeds.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart' show Matcher, predicate;
import 'package:podkast/src/data/rss_feed.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';

final trendingPodcast = Podcast(
  author: 'Alice',
  feedUrl: Uri.parse('https://example.com/trending.xml'),
  title: 'Trending Show',
);

final dartPodcast = Podcast(
  author: 'Bob',
  feedUrl: Uri.parse('https://example.com/dart.xml'),
  title: 'Dart Weekly',
);

final nullSafetyEpisode = Episode(
  audioUrl: Uri.parse('https://example.com/1.mp3'),
  duration: const Duration(minutes: 42),
  guid: '1',
  publishedAt: DateTime.utc(2026, 11, 20, 12),
  title: 'Null safety deep dive',
);

final olderEpisode = Episode(
  audioUrl: Uri.parse('https://example.com/0.mp3'),
  duration: const Duration(minutes: 38),
  guid: '0',
  publishedAt: DateTime.utc(2026, 11, 13, 12),
  title: 'Records and patterns',
);

/// Local show used by the On device tab tests.
final localShow = localShowIn('/music/Podcasts');

/// [localShow], as found in [folder].
PodcastFeed localShowIn(String folder) {
  final dir = '$folder/Archive Talk';
  return PodcastFeed(
    episodes: [
      Episode(
        audioUrl: Uri.file('$dir/ep2.mp3'),
        duration: const Duration(minutes: 55),
        guid: '$dir/ep2.mp3',
        title: 'Old episode 2',
      ),
    ],
    podcast: Podcast(
      author: 'Jane Doe',
      feedUrl: Uri.directory(dir),
      title: 'Archive Talk',
    ),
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
