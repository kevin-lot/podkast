/// Online feeds stored in the database: read from there, refreshed from the
/// network. See the README, "Episodes in the database".
library;

import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../data/episode_source.dart';
import '../data/rss_feed.dart';
import '../db/database.dart';
import '../models/episode.dart';
import '../models/podcast.dart';
import 'podcast_stats.dart';
import 'stored_feeds.dart';

/// Stores online feeds as [Podcasts] and [Episodes] rows and keeps them up
/// to date.
///
/// Merge rules, on each read of a feed:
/// - an episode is identified by its feed and its identifier (see
///   `episodeIdFor`);
/// - episodes in the feed are added, or updated in place: when one was
///   first seen is kept, it's what makes it "new";
/// - an episode gone from the feed is kept, marked removed, while it's in
///   use (listening progress, download, queue, current episode); otherwise
///   it's deleted. Back in the feed, it's no longer marked.
class FeedRepository implements EpisodeSource {
  FeedRepository({
    required this._db,
    required this._fetcher,
    DateTime Function()? clock,
    this.openMaxAge = const Duration(hours: 1),
    this.startMaxAge = const Duration(hours: 6),
    this.concurrency = 4,
  }) : _clock = clock ?? DateTime.now,
       _stored = StoredFeeds(_db);

  final AppDatabase _db;
  final StoredFeeds _stored;
  final FeedFetcher _fetcher;
  final DateTime Function() _clock;

  /// Opening a podcast's page refreshes it when older than this.
  final Duration openMaxAge;

  /// Starting or resuming the app refreshes subscriptions older than this.
  final Duration startMaxAge;

  /// Feeds downloaded at once by [refreshStale].
  final int concurrency;

  /// Refreshes in flight, shared by concurrent callers.
  final _inFlight = <Uri, Future<void>>{};

  @override
  Stream<PodcastFeed?> watch(Podcast podcast) => _stored.watch(podcast.feedUrl);

  @override
  Stream<PodcastStats> watchStats(Podcast podcast) =>
      _stored.watchStats(podcast.feedUrl);

  /// Started and unplayed episodes, by podcast: every stored podcast, the
  /// device folder's included (see [StoredFeeds.watchCounts]).
  Stream<Map<Uri, ListeningCounts>> watchCounts() => _stored.watchCounts();

  /// The stored feed, or null when never read.
  Future<PodcastFeed?> read(Uri feedUrl) => _stored.read(feedUrl);

  @override
  Future<void> refresh(Podcast podcast, {bool force = false}) async {
    if (!force && !await _isStale(podcast.feedUrl, openMaxAge)) return;
    return _refresh(podcast);
  }

  /// Refreshes those of [podcasts] older than [startMaxAge], [concurrency]
  /// at a time. Failures are logged, not thrown: the others carry on.
  Future<void> refreshStale(Iterable<Podcast> podcasts) async => _refreshEach([
    for (final podcast in podcasts)
      if (await _isStale(podcast.feedUrl, startMaxAge)) podcast,
  ]);

  /// Refreshes every one of [podcasts], whatever their age (a pull on the
  /// podcast list), [concurrency] at a time. Failures are logged.
  Future<void> refreshAll(Iterable<Podcast> podcasts) =>
      _refreshEach(podcasts.toList());

  Future<void> _refreshEach(List<Podcast> podcasts) async {
    final pending = podcasts.iterator;
    Future<void> worker() async {
      while (pending.moveNext()) {
        final podcast = pending.current;
        try {
          await _refresh(podcast);
        } on Exception catch (e) {
          debugPrint('Refresh of ${podcast.title} failed: $e');
        }
      }
    }

    await Future.wait([for (var i = 0; i < concurrency; i++) worker()]);
  }

  /// Its page is open: the episodes stored so far are no longer new.
  Future<void> markSeen(Uri feedUrl) =>
      (_db.update(_db.podcasts)
            ..where((p) => p.feedUrl.equals(feedUrl.toString())))
          .write(PodcastsCompanion(seenAt: Value(_clock())));

  /// The latest episodes of the subscriptions (see
  /// [StoredFeeds.watchLatest]).
  Stream<List<({Podcast podcast, Episode episode})>> watchLatest() =>
      _stored.watchLatest();

  /// Forgets a feed and its episodes (unsubscribed, or browsed only).
  Future<void> forget(Uri feedUrl) => forgetAll([feedUrl]);

  Future<void> forgetAll(Iterable<Uri> feedUrls) async {
    final urls = [for (final url in feedUrls) url.toString()];
    if (urls.isEmpty) return;
    final marks = List.filled(urls.length, '?').join(', ');
    final variables = [for (final url in urls) Variable<String>(url)];
    // What the queue, the player or a download points at stays.
    await _db.transaction(() async {
      await _db.customUpdate(
        'DELETE FROM episodes WHERE feed_url IN ($marks) '
        'AND episode_key NOT IN (${StoredFeeds.inUseKeysSql})',
        variables: variables,
        updates: {_db.episodes},
        updateKind: UpdateKind.delete,
      );
      await _db.customUpdate(
        'DELETE FROM podcasts WHERE feed_url IN ($marks) '
        'AND feed_url NOT IN (SELECT feed_url FROM episodes)',
        variables: variables,
        updates: {_db.podcasts},
        updateKind: UpdateKind.delete,
      );
    });
  }

  /// Every stored feed URL.
  Future<List<Uri>> storedFeeds() async => [
    for (final row in await _db.select(_db.podcasts).get())
      Uri.parse(row.feedUrl),
  ];

  Future<bool> _isStale(Uri feedUrl, Duration maxAge) async {
    final row =
        await (_db.selectOnly(_db.podcasts)
              ..addColumns([_db.podcasts.fetchedAt])
              ..where(_db.podcasts.feedUrl.equals(feedUrl.toString())))
            .getSingleOrNull();
    final fetchedAt = row?.read(_db.podcasts.fetchedAt);
    return fetchedAt == null || _clock().difference(fetchedAt) >= maxAge;
  }

  Future<void> _refresh(Podcast podcast) {
    final url = podcast.feedUrl;
    // A block body: `remove` returns this very future, and `whenComplete`
    // would wait for it, forever.
    return _inFlight[url] ??= _fetchAndMerge(podcast).whenComplete(() {
      _inFlight.remove(url);
    });
  }

  Future<void> _fetchAndMerge(Podcast known) async {
    final url = known.feedUrl.toString();
    final stored = await (_db.select(
      _db.podcasts,
    )..where((p) => p.feedUrl.equals(url))).getSingleOrNull();
    final result = await _fetcher.fetchFeed(
      known.feedUrl,
      etag: stored?.etag,
      lastModified: stored?.lastModified,
    );
    final now = _clock();
    switch (result) {
      case FeedNotModified() when stored != null:
        await (_db.update(_db.podcasts)..where((p) => p.feedUrl.equals(url)))
            .write(PodcastsCompanion(fetchedAt: Value(now)));
      case FeedNotModified():
        // No validators were sent: a 304 makes no sense.
        throw const FeedException('Unexpected "not modified"');
      case final FeedFetched fetched:
        await _merge(known, stored, fetched, now);
    }
  }

  Future<void> _merge(
    Podcast known,
    PodcastRow? stored,
    FeedFetched fetched,
    DateTime now,
  ) async {
    final url = known.feedUrl.toString();
    final feed = fetched.feed;
    await _db.transaction(() async {
      final existing = {
        for (final row in await (_db.select(
          _db.episodes,
        )..where((e) => e.feedUrl.equals(url))).get())
          row.episodeKey: row,
      };
      var changed = stored == null;
      final rows = <EpisodesCompanion>[];

      for (final (order, episode) in feed.episodes.indexed) {
        final key = episodeKey(known.feedUrl, episode.guid);
        final before = existing.remove(key);
        final row = StoredFeeds.rowOf(
          known.feedUrl,
          episode,
          order,
          firstSeenAt: before?.firstSeenAt ?? now,
        );
        if (before == null ||
            before.removedAt != null ||
            !_sameContent(before, row)) {
          changed = true;
        }
        rows.add(row);
      }
      // One statement prepared once, not a round trip per episode.
      await _db.batch(
        (batch) => batch.insertAllOnConflictUpdate(_db.episodes, rows),
      );

      // Gone from the feed: kept while in use, else deleted.
      if (existing.isNotEmpty) {
        changed = true;
        final inUse = await _inUse(existing.keys);
        final keep = [
          for (final row in existing.values)
            if (inUse.contains(row.episodeKey) && row.removedAt == null)
              row.episodeKey,
        ];
        final drop = [
          for (final key in existing.keys)
            if (!inUse.contains(key)) key,
        ];
        if (keep.isNotEmpty) {
          await (_db.update(_db.episodes)
                ..where((e) => e.episodeKey.isIn(keep)))
              .write(EpisodesCompanion(removedAt: Value(now)));
        }
        if (drop.isNotEmpty) {
          await (_db.delete(
            _db.episodes,
          )..where((e) => e.episodeKey.isIn(drop))).go();
        }
      }

      final podcast = feed.podcast;
      await _db
          .into(_db.podcasts)
          .insertOnConflictUpdate(
            PodcastsCompanion.insert(
              feedUrl: url,
              title: podcast.title,
              author: Value(podcast.author),
              description: Value(podcast.description),
              // A feed without artwork keeps the directory's.
              artworkUrl: Value(
                podcast.artworkUrl?.toString() ?? stored?.artworkUrl,
              ),
              link: Value(podcast.link?.toString()),
              podcastIndexId: Value(known.id ?? stored?.podcastIndexId),
              itunesId: Value(known.itunesId ?? stored?.itunesId),
              etag: Value(fetched.etag),
              lastModified: Value(fetched.lastModified),
              fetchedAt: Value(now),
              changedAt: Value(changed ? now : stored?.changedAt),
              // First read: what it has isn't new.
              seenAt: stored == null ? Value(now) : const Value.absent(),
            ),
          );
    });
  }

  /// Which of [keys] have listening progress, a download, or a place in
  /// the queue or the player.
  Future<Set<String>> _inUse(Iterable<String> keys) async {
    final list = keys.toList();
    final marks = List.filled(list.length, '?').join(', ');
    final rows = await _db
        .customSelect(
          'SELECT k FROM (SELECT episode_key AS k FROM episode_progress '
          'UNION ${StoredFeeds.inUseKeysSql}) '
          'WHERE k IN ($marks)',
          variables: [for (final key in list) Variable<String>(key)],
          readsFrom: {
            _db.episodeProgressEntries,
            _db.downloads,
            _db.queueItems,
            _db.currentEpisode,
          },
        )
        .get();
    return {for (final row in rows) row.read<String>('k')};
  }

  /// What the feed says about the episode, place in the feed aside.
  static bool _sameContent(EpisodeRow before, EpisodesCompanion after) =>
      before.title == after.title.value &&
      before.audioUrl == after.audioUrl.value &&
      before.mimeType == after.mimeType.value &&
      before.sizeInBytes == after.sizeInBytes.value &&
      before.description == after.description.value &&
      _sameSecond(before.publishedAt, after.publishedAt.value) &&
      before.durationMs == after.durationMs.value &&
      before.imageUrl == after.imageUrl.value &&
      before.link == after.link.value;

  /// Dates are stored to the second.
  static bool _sameSecond(DateTime? a, DateTime? b) =>
      _seconds(a) == _seconds(b);

  static int? _seconds(DateTime? date) =>
      date == null ? null : date.millisecondsSinceEpoch ~/ 1000;
}
