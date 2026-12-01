import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/foundation.dart';

import '../db/database.dart';
import '../library/stored_feeds.dart';
import '../models/episode.dart';
import '../models/podcast.dart';
import 'playback.dart';

/// Persists the "up next" queue, and the episode in the player, across
/// restarts.
abstract interface class QueueStore {
  Future<List<NowPlaying>> load();
  Future<void> save(List<NowPlaying> queue);

  /// The episode in the player when the app last ran, if any.
  Future<NowPlaying?> loadCurrent();
  Future<void> saveCurrent(NowPlaying? current);
}

/// The queue and the player's episode as episode keys: their episodes and
/// podcasts are read from [Episodes] and [Podcasts] rows (current titles
/// and links), kept while they're pointed at (see
/// [StoredFeeds.inUseKeysSql]).
class DatabaseQueueStore implements QueueStore {
  DatabaseQueueStore(this._db) : _stored = StoredFeeds(_db);

  final AppDatabase _db;
  final StoredFeeds _stored;

  @override
  Future<List<NowPlaying>> load() async {
    final rows = await (_db.select(
      _db.queueItems,
    )..orderBy([(q) => OrderingTerm(expression: q.position)])).get();
    final items = await _stored.itemsOf(rows.map((r) => r.episodeKey));
    return [for (final row in rows) ?_item(items, row.episodeKey)];
  }

  @override
  Future<NowPlaying?> loadCurrent() async {
    final row = await _db.select(_db.currentEpisode).getSingleOrNull();
    if (row == null) return null;
    return _item(await _stored.itemsOf([row.episodeKey]), row.episodeKey);
  }

  /// [key]'s episode, or null when its row is gone (a deleted file).
  static NowPlaying? _item(
    Map<String, ({Podcast podcast, Episode episode})> items,
    String key,
  ) {
    final item = items[key];
    if (item == null) {
      debugPrint('Queue: no episode for $key, left out');
      return null;
    }
    return NowPlaying(podcast: item.podcast, episode: item.episode);
  }

  @override
  Future<void> saveCurrent(NowPlaying? current) async {
    if (current == null) {
      await _db.delete(_db.currentEpisode).go();
      return;
    }
    await _stored.keep(current.podcast, current.episode);
    await _db
        .into(_db.currentEpisode)
        .insertOnConflictUpdate(
          CurrentEpisodeCompanion.insert(
            id: const Value(0),
            episodeKey: _keyOf(current),
          ),
        );
  }

  /// Rewrites the whole queue: it's short, and this keeps positions dense.
  @override
  Future<void> save(List<NowPlaying> queue) => _db.transaction(() async {
    for (final item in queue) {
      await _stored.keep(item.podcast, item.episode);
    }
    await _db.delete(_db.queueItems).go();
    await _db.batch((batch) {
      batch.insertAll(_db.queueItems, [
        for (final (index, item) in queue.indexed)
          QueueItemsCompanion.insert(position: index, episodeKey: _keyOf(item)),
      ]);
    });
  });

  static String _keyOf(NowPlaying item) =>
      episodeKey(item.podcast.feedUrl, item.episode.guid);
}

class InMemoryQueueStore implements QueueStore {
  List<NowPlaying> saved = const [];
  NowPlaying? current;

  @override
  Future<NowPlaying?> loadCurrent() async => current;

  @override
  Future<void> saveCurrent(NowPlaying? current) async => this.current = current;

  @override
  Future<List<NowPlaying>> load() async => saved;

  @override
  Future<void> save(List<NowPlaying> queue) async => saved = List.of(queue);
}
