/// Podcasts and episodes as the database stores them, online or local: see
/// [StoredFeeds].
library;

import 'dart:async';

import 'package:drift/drift.dart';

import '../data/rss_feed.dart';
import '../db/database.dart';
import '../models/episode.dart';
import '../models/podcast.dart';
import '../playback/listening_history.dart' show minResumePosition;
import 'podcast_stats.dart';

/// Reads the [Podcasts] and [Episodes] rows of a feed, and their listening
/// summary. Shared by the online feeds (`FeedRepository`) and the device
/// folder (`LocalLibrary`): they differ in how the rows are written, not in
/// how they're read.
class StoredFeeds {
  const StoredFeeds(this._db);

  final AppDatabase _db;

  /// The stored feed, again on every change; null while never stored.
  ///
  /// The tables are watched whole: another feed's refresh wakes this one
  /// too. An online feed is then read again only when its own row changed
  /// (each read of it sets `fetchedAt`, each change `changedAt`); a device
  /// folder's rows carry no such mark, it's read every time.
  Stream<PodcastFeed?> watch(Uri feedUrl) {
    final url = feedUrl.toString();
    final marked = !feedUrl.isScheme('file');
    PodcastRow? last;
    var first = true;
    Future<_Read> read(_) async {
      final row = await _row(url);
      if (!first && marked && row == last) return const _Read.same();
      first = false;
      last = row;
      return _Read(row == null ? null : await _feedOf(row));
    }

    return _db
        .customSelect('SELECT 1', readsFrom: {_db.podcasts, _db.episodes})
        .watch()
        .asyncMap(read)
        .where((read) => !read.same)
        .map((read) => read.feed);
  }

  /// The stored feed, or null when never stored.
  Future<PodcastFeed?> read(Uri feedUrl) async {
    final row = await _row(feedUrl.toString());
    return row == null ? null : _feedOf(row);
  }

  Future<PodcastRow?> _row(String url) => (_db.select(
    _db.podcasts,
  )..where((p) => p.feedUrl.equals(url))).getSingleOrNull();

  Future<PodcastFeed> _feedOf(PodcastRow row) async {
    final episodes =
        await (_db.select(_db.episodes)
              ..where((e) => e.feedUrl.equals(row.feedUrl))
              ..orderBy([
                // Newest first, undated ones last, in feed order.
                (e) => OrderingTerm(
                  expression: e.publishedAt,
                  mode: OrderingMode.desc,
                  nulls: NullsOrder.last,
                ),
                (e) => OrderingTerm(expression: e.feedOrder),
              ]))
            .get();
    return PodcastFeed(
      podcast: podcastOf(row),
      episodes: [for (final e in episodes) episodeOf(e)],
      cachedAt: row.fetchedAt,
    );
  }

  /// The listening summary, computed by the database: counts and sums over
  /// the episodes joined with their progress and downloads, and the
  /// publishing rhythm (the median gap between the latest 12 episodes).
  Stream<PodcastStats> watchStats(Uri feedUrl) {
    final url = Variable<String>(feedUrl.toString());
    final resumeMs = Variable<int>(minResumePosition.inMilliseconds);
    final done = Variable<int>(DownloadStatus.done.index);
    // Unfinished: what's left, from the resume point (none below 5 s).
    const leftMs =
        'MAX(COALESCE(p.duration_ms, e.duration_ms) - '
        'CASE WHEN p.position_ms >= ?2 THEN p.position_ms ELSE 0 END, 0)';
    final counts = _db.customSelect(
      'SELECT COUNT(*) AS total, '
      'COALESCE(SUM(p.finished = 1), 0) AS played, '
      'COALESCE(SUM(p.finished = 0 AND p.position_ms >= ?2), 0) AS started, '
      'COALESCE(SUM(CASE WHEN p.finished = 1 THEN 0 ELSE $leftMs END), 0) '
      '  AS left_ms, '
      'COALESCE(SUM(COALESCE(p.finished, 0) = 0 AND '
      '  COALESCE(p.duration_ms, e.duration_ms) IS NULL), 0) AS unknown, '
      'COALESCE(SUM(d.status = ?3), 0) AS downloaded, '
      'MIN(e.published_at) AS first_published '
      'FROM episodes e '
      'LEFT JOIN episode_progress p ON p.episode_key = e.episode_key '
      'LEFT JOIN downloads d ON d.episode_key = e.episode_key '
      'WHERE e.feed_url = ?1',
      variables: [url, resumeMs, done],
      readsFrom: {_db.episodes, _db.episodeProgressEntries, _db.downloads},
    );
    return counts.watchSingle().asyncMap((row) async {
      final firstPublished = row.read<int?>('first_published');
      return PodcastStats(
        total: row.read<int>('total'),
        played: row.read<int>('played'),
        started: row.read<int>('started'),
        left: Duration(milliseconds: row.read<int>('left_ms')),
        leftIsPartial: row.read<int>('unknown') > 0,
        downloaded: row.read<int>('downloaded'),
        cadence: await _cadence(url),
        firstPublished: firstPublished == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                firstPublished * 1000,
                isUtc: true,
              ),
      );
    });
  }

  /// The median gap between the latest 12 dated episodes, so a past hiatus
  /// or a burst of bonus episodes doesn't skew it; with at least 4 of them,
  /// null otherwise.
  Future<Duration?> _cadence(Variable<String> url) async {
    final row = await _db
        .customSelect(
          'WITH recent AS ('
          '  SELECT published_at AS at FROM episodes '
          '  WHERE feed_url = ?1 AND published_at IS NOT NULL '
          '  ORDER BY published_at DESC LIMIT 12), '
          'gaps AS ('
          '  SELECT at - LAG(at) OVER (ORDER BY at) AS gap FROM recent), '
          'valid AS (SELECT gap FROM gaps WHERE gap IS NOT NULL) '
          'SELECT gap FROM valid '
          'WHERE (SELECT COUNT(*) FROM valid) >= 3 '
          'ORDER BY gap LIMIT 1 OFFSET (SELECT COUNT(*) FROM valid) / 2',
          variables: [url],
          readsFrom: {_db.episodes},
        )
        .getSingleOrNull();
    final seconds = row?.read<int>('gap');
    return seconds == null ? null : Duration(seconds: seconds);
  }

  /// For every stored podcast (online or local), live: how many episodes
  /// are started (past the resume threshold) and not finished, how many
  /// aren't finished at all, and how many are new: first seen after its
  /// page was last open ([Podcasts.seenAt]), and not started.
  Stream<Map<Uri, ListeningCounts>> watchCounts() => _db
      .customSelect(
        'SELECT e.feed_url AS feed, '
        'COALESCE(SUM(p.finished = 0 AND p.position_ms >= ?1), 0) '
        '  AS started, '
        'SUM(COALESCE(p.finished, 0) = 0) AS unplayed, '
        'COALESCE(SUM(s.seen_at IS NOT NULL AND e.first_seen_at > s.seen_at '
        '  AND e.removed_at IS NULL AND COALESCE(p.finished, 0) = 0 '
        '  AND COALESCE(p.position_ms, 0) < ?1), 0) AS fresh '
        'FROM episodes e '
        'JOIN podcasts s ON s.feed_url = e.feed_url '
        'LEFT JOIN episode_progress p ON p.episode_key = e.episode_key '
        'GROUP BY e.feed_url',
        variables: [Variable<int>(minResumePosition.inMilliseconds)],
        readsFrom: {_db.episodes, _db.episodeProgressEntries, _db.podcasts},
      )
      .watch()
      .map(
        (rows) => {
          for (final row in rows)
            Uri.parse(row.read<String>('feed')): (
              started: row.read<int>('started'),
              unplayed: row.read<int>('unplayed'),
              fresh: row.read<int>('fresh'),
            ),
        },
      );

  /// The latest episodes of the subscriptions, newest first, live: the
  /// "Latest episodes" list. Episodes gone from their feed are left out.
  Stream<List<({Podcast podcast, Episode episode})>> watchLatest({
    int limit = 100,
  }) {
    final subscribed = _db.selectOnly(_db.subscriptions)
      ..addColumns([_db.subscriptions.feedUrl]);
    final query =
        _db.select(_db.episodes).join([
            innerJoin(
              _db.podcasts,
              _db.podcasts.feedUrl.equalsExp(_db.episodes.feedUrl),
            ),
          ])
          ..where(
            _db.episodes.feedUrl.isInQuery(subscribed) &
                _db.episodes.removedAt.isNull() &
                _db.episodes.publishedAt.isNotNull(),
          )
          ..orderBy([
            OrderingTerm(
              expression: _db.episodes.publishedAt,
              mode: OrderingMode.desc,
            ),
          ])
          ..limit(limit);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          (
            podcast: podcastOf(row.readTable(_db.podcasts)),
            episode: episodeOf(row.readTable(_db.episodes)),
          ),
      ],
    );
  }

  /// Episode keys the queue, the player and downloads point at: their
  /// [Episodes] rows (and their [Podcasts] rows) are kept, even once gone
  /// from the feed or unsubscribed.
  static const inUseKeysSql =
      'SELECT episode_key FROM downloads '
      'UNION SELECT episode_key FROM queue_items '
      'UNION SELECT episode_key FROM current_episode';

  /// The stored episodes of [keys], with their podcasts, by key; keys
  /// without a row are left out.
  Future<Map<String, ({Podcast podcast, Episode episode})>> itemsOf(
    Iterable<String> keys,
  ) async {
    final wanted = keys.toSet().toList();
    if (wanted.isEmpty) return {};
    final rows = await (_db.select(_db.episodes).join([
      innerJoin(
        _db.podcasts,
        _db.podcasts.feedUrl.equalsExp(_db.episodes.feedUrl),
      ),
    ])..where(_db.episodes.episodeKey.isIn(wanted))).get();
    return {
      for (final row in rows)
        row.readTable(_db.episodes).episodeKey: (
          podcast: podcastOf(row.readTable(_db.podcasts)),
          episode: episodeOf(row.readTable(_db.episodes)),
        ),
    };
  }

  /// Stores [episode] of [podcast] unless it's stored already, before the
  /// queue, the player or a download points at it.
  Future<void> keep(Podcast podcast, Episode episode) async {
    await keepPodcast(podcast);
    await _db
        .into(_db.episodes)
        .insert(
          rowOf(podcast.feedUrl, episode, 0, firstSeenAt: DateTime.now()),
          mode: InsertMode.insertOrIgnore,
        );
  }

  /// Stores [podcast] unless it's stored already; a stored one gets what
  /// it lacks (ids from a directory, artwork), the feed's details win.
  Future<void> keepPodcast(Podcast podcast) async {
    final url = podcast.feedUrl.toString();
    await _db
        .into(_db.podcasts)
        .insert(
          PodcastsCompanion.insert(
            feedUrl: url,
            title: podcast.title,
            author: Value(podcast.author),
            description: Value(podcast.description),
            artworkUrl: Value(podcast.artworkUrl?.toString()),
            link: Value(podcast.link?.toString()),
            podcastIndexId: Value(podcast.id),
            itunesId: Value(podcast.itunesId),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    await _db.customUpdate(
      'UPDATE podcasts SET '
      'artwork_url = COALESCE(artwork_url, ?2), '
      'link = COALESCE(link, ?3), '
      'podcast_index_id = COALESCE(podcast_index_id, ?4), '
      'itunes_id = COALESCE(itunes_id, ?5) '
      'WHERE feed_url = ?1',
      variables: [
        Variable<String>(url),
        Variable<String>(podcast.artworkUrl?.toString()),
        Variable<String>(podcast.link?.toString()),
        Variable<int>(podcast.id),
        Variable<int>(podcast.itunesId),
      ],
      updates: {_db.podcasts},
    );
  }

  /// The row of [episode], [order]th in its feed.
  static EpisodesCompanion rowOf(
    Uri feedUrl,
    Episode episode,
    int order, {
    required DateTime firstSeenAt,
  }) => EpisodesCompanion.insert(
    episodeKey: episodeKey(feedUrl, episode.guid),
    feedUrl: feedUrl.toString(),
    guid: episode.guid,
    title: episode.title,
    audioUrl: episode.audioUrl.toString(),
    mimeType: Value(episode.mimeType),
    sizeInBytes: Value(episode.sizeInBytes),
    description: Value(episode.description),
    publishedAt: Value(episode.publishedAt),
    durationMs: Value(episode.duration?.inMilliseconds),
    imageUrl: Value(episode.imageUrl?.toString()),
    link: Value(episode.link?.toString()),
    feedOrder: order,
    firstSeenAt: firstSeenAt,
    // Back in the feed (or still there): not removed.
    removedAt: const Value(null),
  );

  static Podcast podcastOf(PodcastRow row) => Podcast(
    title: row.title,
    feedUrl: Uri.parse(row.feedUrl),
    id: row.podcastIndexId,
    itunesId: row.itunesId,
    author: row.author,
    description: row.description,
    artworkUrl: _uri(row.artworkUrl),
    link: _uri(row.link),
  );

  static Episode episodeOf(EpisodeRow row) => Episode(
    guid: row.guid,
    title: row.title,
    audioUrl: Uri.parse(row.audioUrl),
    mimeType: row.mimeType,
    sizeInBytes: row.sizeInBytes,
    description: row.description,
    publishedAt: row.publishedAt?.toUtc(),
    duration: switch (row.durationMs) {
      final ms? => Duration(milliseconds: ms),
      null => null,
    },
    imageUrl: _uri(row.imageUrl),
    link: _uri(row.link),
  );

  static Uri? _uri(String? value) => value == null ? null : Uri.tryParse(value);
}

/// A read of [StoredFeeds.watch]: the feed, or nothing new ([same]).
class _Read {
  const _Read(this.feed) : same = false;
  const _Read.same() : feed = null, same = true;

  final PodcastFeed? feed;
  final bool same;
}
