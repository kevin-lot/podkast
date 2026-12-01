import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../db/database.dart';
import '../models/episode.dart';
import '../models/podcast.dart';

/// Within this much of the end, an episode counts as finished.
const finishedThreshold = Duration(seconds: 10);

/// Below this, there's nothing worth resuming.
const minResumePosition = Duration(seconds: 5);

/// How far a listener got in one episode.
@immutable
class EpisodeProgress {
  const EpisodeProgress({
    required this.position,
    required this.updatedAt,
    this.duration,
    this.completed = false,
  });

  final Duration position;
  final Duration? duration;

  /// The "finished" state, stored: set when the episode was listened to the
  /// end (or to its last [finishedThreshold]), cleared when it's started
  /// again. See [ListeningHistory.record].
  final bool completed;
  final DateTime updatedAt;

  bool get isFinished => completed;

  /// Whether [position] is at the end of an episode lasting [duration].
  static bool reachedEnd(Duration position, Duration? duration) =>
      duration != null &&
      duration > Duration.zero &&
      position >= duration - finishedThreshold;

  /// Fraction listened, between 0 and 1, when the duration is known.
  double? get fraction {
    if (isFinished) return 1;
    final total = duration?.inMilliseconds ?? 0;
    if (total == 0) return null;
    return (position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  /// Where to start playing again, or `null` to start from the beginning.
  Duration? get resumePosition =>
      isFinished || position < minResumePosition ? null : position;

  @override
  bool operator ==(Object other) =>
      other is EpisodeProgress &&
      other.position == position &&
      other.duration == duration &&
      other.completed == completed &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(position, duration, completed, updatedAt);
}

/// Persists [EpisodeProgress] entries by key.
abstract interface class ProgressStore {
  Future<Map<String, EpisodeProgress>> loadAll();
  Future<void> save(String key, EpisodeProgress progress);

  /// Saves many entries at once.
  Future<void> saveAll(Map<String, EpisodeProgress> entries);
  Future<void> removeAll(Set<String> keys);
}

/// [ProgressStore] in the app database (`episode_progress` table).
class DatabaseProgressStore implements ProgressStore {
  DatabaseProgressStore(this._db);

  final AppDatabase _db;

  @override
  Future<Map<String, EpisodeProgress>> loadAll() async {
    final rows = await _db.select(_db.episodeProgressEntries).get();
    return {
      for (final row in rows)
        row.episodeKey: EpisodeProgress(
          position: Duration(milliseconds: row.positionMs),
          duration: switch (row.durationMs) {
            final int ms => Duration(milliseconds: ms),
            null => null,
          },
          completed: row.finished,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
            row.updatedAtMs,
            isUtc: true,
          ),
        ),
    };
  }

  @override
  Future<void> save(String key, EpisodeProgress progress) => _db
      .into(_db.episodeProgressEntries)
      .insertOnConflictUpdate(_row(key, progress));

  /// Saves many entries in one transaction.
  @override
  Future<void> saveAll(Map<String, EpisodeProgress> entries) => _db.batch((
    batch,
  ) {
    batch.insertAllOnConflictUpdate(_db.episodeProgressEntries, [
      for (final MapEntry(:key, :value) in entries.entries) _row(key, value),
    ]);
  });

  @override
  Future<void> removeAll(Set<String> keys) async {
    if (keys.isEmpty) return;
    await (_db.delete(
      _db.episodeProgressEntries,
    )..where((e) => e.episodeKey.isIn(keys))).go();
  }

  static EpisodeProgressEntriesCompanion _row(String key, EpisodeProgress p) =>
      EpisodeProgressEntriesCompanion.insert(
        episodeKey: key,
        positionMs: p.position.inMilliseconds,
        durationMs: Value(p.duration?.inMilliseconds),
        finished: Value(p.completed),
        updatedAtMs: p.updatedAt.millisecondsSinceEpoch,
      );
}

/// [ProgressStore] that keeps everything in memory (tests, previews).
class InMemoryProgressStore implements ProgressStore {
  InMemoryProgressStore([Map<String, EpisodeProgress>? initial])
    : entries = {...?initial};

  final Map<String, EpisodeProgress> entries;

  @override
  Future<Map<String, EpisodeProgress>> loadAll() async => {...entries};

  @override
  Future<void> save(String key, EpisodeProgress progress) async =>
      entries[key] = progress;

  @override
  Future<void> saveAll(Map<String, EpisodeProgress> entries) async =>
      this.entries.addAll(entries);

  @override
  Future<void> removeAll(Set<String> keys) async =>
      entries.removeWhere((key, _) => keys.contains(key));
}

/// How many episodes keep their progress, online and local together.
const maxHistoryEntries = 50000;

/// Listening progress for every episode, kept in memory and persisted.
///
/// Reads are synchronous so list tiles can render without awaiting.
///
/// Holds at most [maxEntries] episodes: beyond that, the least recently
/// updated ones are forgotten (they show as unplayed again). Entries are all
/// kept in memory (~200 bytes each) for synchronous reads.
class ListeningHistory extends ChangeNotifier {
  ListeningHistory(
    this._store, {
    DateTime Function()? clock,
    this.maxEntries = maxHistoryEntries,
  }) : assert(maxEntries > 0),
       _clock = clock ?? DateTime.now;

  final ProgressStore _store;
  final DateTime Function() _clock;
  final int maxEntries;
  final Map<String, EpisodeProgress> _entries = {};

  int get length => _entries.length;

  /// The episodes of [podcast] listened to the end, by guid.
  Set<String> finishedGuidsOf(Podcast podcast) {
    final prefix = '${podcast.feedUrl}#';
    return {
      for (final MapEntry(:key, :value) in _entries.entries)
        if (value.isFinished && key.startsWith(prefix))
          key.substring(prefix.length),
    };
  }

  /// Loads saved progress. Call once at startup.
  Future<void> load() async {
    final saved = await _store.loadAll();
    // Anything recorded before loading finished is newer: keep it.
    for (final MapEntry(:key, :value) in saved.entries) {
      _entries.putIfAbsent(key, () => value);
    }
    // Also trims history saved before the limit existed.
    await _evictOldest();
    notifyListeners();
  }

  static String keyFor(Podcast podcast, Episode episode) =>
      episodeKey(podcast.feedUrl, episode.guid);

  EpisodeProgress? progressOf(Podcast podcast, Episode episode) =>
      _entries[keyFor(podcast, episode)];

  /// Records how far playback got.
  ///
  /// The episode is marked finished when [completed] (playback ended) or
  /// when [position] is in its last [finishedThreshold]; any earlier
  /// position clears that, e.g. starting a finished episode again from 0.
  Future<void> record(
    Podcast podcast,
    Episode episode, {
    required Duration position,
    Duration? duration,
    bool completed = false,
  }) async {
    final key = keyFor(podcast, episode);
    final progress = _progress(
      key,
      episode,
      position: position,
      duration: duration,
      completed: completed,
    );
    if (progress == null) return;
    _entries[key] = progress;
    notifyListeners();
    await _store.save(key, progress);
    await _evictOldest();
  }

  /// [episodes] of [podcast] as listened to the end, at once: one
  /// notification and one write, however many (hundreds, from a
  /// selection). The episode in the player goes through the player
  /// instead (see `Playback.markPlayed`).
  Future<void> markAllPlayed(Podcast podcast, Iterable<Episode> episodes) =>
      _recordAll(podcast, episodes, (episode) {
        final duration =
            progressOf(podcast, episode)?.duration ?? episode.duration;
        return (position: duration ?? Duration.zero, completed: true);
      });

  /// [episodes] of [podcast] back to unplayed, at once (see
  /// [markAllPlayed]).
  Future<void> markAllUnplayed(Podcast podcast, Iterable<Episode> episodes) =>
      _recordAll(
        podcast,
        episodes,
        (_) => (position: Duration.zero, completed: false),
      );

  Future<void> _recordAll(
    Podcast podcast,
    Iterable<Episode> episodes,
    ({Duration position, bool completed}) Function(Episode) target,
  ) async {
    final changed = <String, EpisodeProgress>{};
    for (final episode in episodes) {
      final key = keyFor(podcast, episode);
      final (:position, :completed) = target(episode);
      final progress = _progress(
        key,
        episode,
        position: position,
        completed: completed,
      );
      if (progress != null) changed[key] = progress;
    }
    if (changed.isEmpty) return;
    _entries.addAll(changed);
    notifyListeners();
    await _store.saveAll(changed);
    await _evictOldest();
  }

  /// The new progress of [key], or null when it wouldn't change.
  EpisodeProgress? _progress(
    String key,
    Episode episode, {
    required Duration position,
    Duration? duration,
    bool completed = false,
  }) {
    final previous = _entries[key];
    final total = duration ?? previous?.duration ?? episode.duration;
    final progress = EpisodeProgress(
      position: position,
      duration: total,
      completed: completed || EpisodeProgress.reachedEnd(position, total),
      updatedAt: _clock(),
    );
    if (previous != null &&
        previous.position == progress.position &&
        previous.completed == progress.completed &&
        previous.duration == progress.duration) {
      return null;
    }
    return progress;
  }

  /// Marks [episode] as listened to the end ("Played"), by hand.
  Future<void> markPlayed(Podcast podcast, Episode episode) {
    final duration = progressOf(podcast, episode)?.duration ?? episode.duration;
    return record(
      podcast,
      episode,
      position: duration ?? Duration.zero,
      duration: duration,
      completed: true,
    );
  }

  /// Clears "Played": the episode starts over from the beginning.
  Future<void> markUnplayed(Podcast podcast, Episode episode) =>
      record(podcast, episode, position: Duration.zero);

  /// Forgets every episode whose feed URL and guid match [test], e.g. local
  /// files that were deleted. Returns how many were forgotten.
  Future<int> forgetWhere(
    bool Function(String feedUrl, String guid) test,
  ) async {
    final stale = {
      for (final key in _entries.keys)
        if (_splitKey(key) case (final feed, final guid) when test(feed, guid))
          key,
    };
    if (stale.isEmpty) return 0;
    _entries.removeWhere((key, _) => stale.contains(key));
    notifyListeners();
    await _store.removeAll(stale);
    return stale.length;
  }

  /// Inverse of [keyFor]. The first `#` separates the two parts: feed URLs
  /// encode a literal `#` as `%23` (local folders) or carry it in a fragment,
  /// which podcast feeds don't use.
  static (String, String)? _splitKey(String key) {
    final hash = key.indexOf('#');
    return hash < 0 ? null : (key.substring(0, hash), key.substring(hash + 1));
  }

  /// Forgets the least recently updated entries beyond [maxEntries].
  ///
  /// Once over the limit, frees 1% more than needed, so the sort runs rarely
  /// rather than on every save (every 5 s while playing).
  Future<void> _evictOldest() async {
    if (_entries.length <= maxEntries) return;
    final excess = _entries.length - maxEntries + maxEntries ~/ 100;
    final oldest =
        (_entries.entries.toList()
              ..sort((a, b) => a.value.updatedAt.compareTo(b.value.updatedAt)))
            .take(excess)
            .map((e) => e.key)
            .toSet();
    _entries.removeWhere((key, _) => oldest.contains(key));
    notifyListeners();
    await _store.removeAll(oldest);
  }
}
