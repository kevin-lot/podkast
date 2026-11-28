import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;

import '../db/database.dart';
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

class DatabaseQueueStore implements QueueStore {
  DatabaseQueueStore(this._db);

  final AppDatabase _db;

  @override
  Future<List<NowPlaying>> load() async {
    final rows = await (_db.select(
      _db.queueItems,
    )..orderBy([(q) => OrderingTerm(expression: q.position)])).get();
    return [
      for (final row in rows)
        NowPlaying(
          podcast: Podcast.fromJson(
            jsonDecode(row.podcastJson) as Map<String, Object?>,
          ),
          episode: Episode.fromJson(
            jsonDecode(row.episodeJson) as Map<String, Object?>,
          ),
        ),
    ];
  }

  @override
  Future<NowPlaying?> loadCurrent() async {
    final row = await _db.select(_db.currentEpisode).getSingleOrNull();
    if (row == null) return null;
    return NowPlaying(
      podcast: Podcast.fromJson(
        jsonDecode(row.podcastJson) as Map<String, Object?>,
      ),
      episode: Episode.fromJson(
        jsonDecode(row.episodeJson) as Map<String, Object?>,
      ),
    );
  }

  @override
  Future<void> saveCurrent(NowPlaying? current) async {
    if (current == null) {
      await _db.delete(_db.currentEpisode).go();
      return;
    }
    await _db
        .into(_db.currentEpisode)
        .insertOnConflictUpdate(
          CurrentEpisodeCompanion.insert(
            id: const Value(0),
            podcastJson: jsonEncode(current.podcast.toJson()),
            episodeJson: jsonEncode(current.episode.toJson()),
          ),
        );
  }

  /// Rewrites the whole queue: it's short, and this keeps positions dense.
  @override
  Future<void> save(List<NowPlaying> queue) => _db.transaction(() async {
    await _db.delete(_db.queueItems).go();
    await _db.batch((batch) {
      batch.insertAll(_db.queueItems, [
        for (final (index, item) in queue.indexed)
          QueueItemsCompanion.insert(
            position: index,
            podcastJson: jsonEncode(item.podcast.toJson()),
            episodeJson: jsonEncode(item.episode.toJson()),
          ),
      ]);
    });
  });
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
