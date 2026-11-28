/// Where a podcast's page gets its episodes from.
library;

import '../library/podcast_stats.dart';
import '../models/podcast.dart';
import 'rss_feed.dart';

/// Episodes of a podcast, as known now and as they change: an online feed
/// stored in the database (`FeedRepository`) or a folder on the device
/// (`LocalLibrary`).
abstract interface class EpisodeSource {
  /// The podcast and its episodes, newest first, then again on every
  /// change. Null while nothing is known yet (never read).
  Stream<PodcastFeed?> watch(Podcast podcast);

  /// Reads the episodes again. Without [force], only when what's known is
  /// stale. Throws when it fails (e.g. offline); what's known stays.
  Future<void> refresh(Podcast podcast, {bool force = false});

  /// The listening summary of the podcast, then again on every change
  /// (episodes, progress, downloads).
  Stream<PodcastStats> watchStats(Podcast podcast);
}
