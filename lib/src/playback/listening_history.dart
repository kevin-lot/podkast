import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../db/database.dart';
import '../models/episode.dart';
import '../models/podcast.dart';

/// Within this much of the end, an episode counts as finished.
const finishedThreshold = Duration(seconds: 10);

/// How many episodes keep their progress, online and local together.
const maxHistoryEntries = 50000;

/// Below this, there's nothing worth resuming.
const minResumePosition = Duration(seconds: 5);

/// Persists [EpisodeProgress] entries by key.
abstract interface class ProgressStore {
  Future<Map<String, EpisodeProgress>> loadAll();
  Future<void> removeAll(Set<String> keys);

  Future<void> save(String key, EpisodeProgress progress);

  /// Saves many entries at once.
  Future<void> saveAll(Map<String, EpisodeProgress> entries);
}

/// [ProgressStore] in the app database (`episode_progress` table).
class DatabaseProgressStore implements ProgressStore {
  DatabaseProgressStore(this._db);

  final AppDatabase _db;

  static EpisodeProgressEntriesCompanion _row(String key, EpisodeProgress p) =>
      EpisodeProgressEntriesCompanion.insert(
        durationMs: Value(p.duration?.inMilliseconds),
        episodeKey: key,
        finished: Value(p.completed),
        positionMs: p.position.inMilliseconds,
        updatedAtMs: p.updatedAt.millisecondsSinceEpoch,
      );

  @override
  Future<Map<String, EpisodeProgress>> loadAll() async {
    final rows = await _db.select(_db.episodeProgressEntries).get();
    return {
      for (final row in rows)
        row.episodeKey: EpisodeProgress(
          completed: row.finished,
          duration: switch (row.durationMs) {
            final int ms => Duration(milliseconds: ms),
            null => null,
          },
          position: Duration(milliseconds: row.positionMs),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
            row.updatedAtMs,
            isUtc: true,
          ),
        ),
    };
  }

  @override
  Future<void> removeAll(Set<String> keys) async {
    if (keys.isEmpty) return;
    await (_db.delete(
      _db.episodeProgressEntries,
    )..where((e) => e.episodeKey.isIn(keys))).go();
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
}

/// How far a listener got in one episode.
@immutable
class EpisodeProgress {
  const EpisodeProgress({
    required this.position,
    required this.updatedAt,
    this.completed = false,
    this.duration,
  });

  /// Stored "finished": set at the end or in the last [finishedThreshold],
  /// cleared when started again.
  final bool completed;

  final Duration? duration;
  final Duration position;
  final DateTime updatedAt;

  /// Fraction listened, between 0 and 1, when the duration is known.
  double? get fraction {
    if (isFinished) return 1;
    final total = duration?.inMilliseconds ?? 0;
    if (total == 0) return null;
    return (position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  int get hashCode => Object.hash(position, duration, completed, updatedAt);

  bool get isFinished => completed;

  /// Where to start playing again, or `null` to start from the beginning.
  Duration? get resumePosition =>
      isFinished || position < minResumePosition ? null : position;

  /// Whether [position] is at the end of an episode lasting [duration].
  static bool reachedEnd(Duration position, Duration? duration) =>
      duration != null &&
      duration > Duration.zero &&
      position >= duration - finishedThreshold;

  @override
  bool operator ==(Object other) =>
      other is EpisodeProgress &&
      other.position == position &&
      other.duration == duration &&
      other.completed == completed &&
      other.updatedAt == updatedAt;
}

/// [ProgressStore] that keeps everything in memory (tests, previews).
class InMemoryProgressStore implements ProgressStore {
  InMemoryProgressStore([Map<String, EpisodeProgress>? initial])
    : entries = {...?initial};

  final Map<String, EpisodeProgress> entries;

  @override
  Future<Map<String, EpisodeProgress>> loadAll() async => {...entries};

  @override
  Future<void> removeAll(Set<String> keys) async =>
      entries.removeWhere((key, _) => keys.contains(key));

  @override
  Future<void> save(String key, EpisodeProgress progress) async =>
      entries[key] = progress;

  @override
  Future<void> saveAll(Map<String, EpisodeProgress> entries) async =>
      this.entries.addAll(entries);
}

/// Listening progress of each episode, in memory for synchronous reads. At
/// most [maxEntries]: the oldest are forgotten.
class ListeningHistory extends ChangeNotifier {
  ListeningHistory(
    this._store, {
    DateTime Function()? clock,
    this.maxEntries = maxHistoryEntries,
  }) : assert(maxEntries > 0),
       _clock = clock ?? DateTime.now;

  final Map<String, EpisodeProgress> _entries = {};

  final int maxEntries;
  final DateTime Function() _clock;
  final ProgressStore _store;

  int get length => _entries.length;

  static String keyFor(Podcast podcast, Episode episode) =>
      episodeKey(podcast.feedUrl, episode.guid);

  /// Inverse of [keyFor]. The first `#` splits it. Feed URLs write `#` as
  /// `%23`, or put it in a fragment, which feeds do not use.
  static (String, String)? _splitKey(String key) {
    final hash = key.indexOf('#');
    return hash < 0 ? null : (key.substring(0, hash), key.substring(hash + 1));
  }

  /// The episodes of [podcast] listened to the end, by guid.
  Set<String> finishedGuidsOf(Podcast podcast) {
    final prefix = '${podcast.feedUrl}#';
    return {
      for (final MapEntry(:key, :value) in _entries.entries)
        if (value.isFinished && key.startsWith(prefix))
          key.substring(prefix.length),
    };
  }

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

  /// Marks [episodes] played in one write and one notification. The episode
  /// in the player goes through `Playback.markPlayed`.
  Future<void> markAllPlayed(Podcast podcast, Iterable<Episode> episodes) =>
      _recordAll(
        podcast,
        episodes,
        (episode) => (position: _endOf(podcast, episode), completed: true),
      );

  /// [episodes] of [podcast] back to unplayed, at once (see
  /// [markAllPlayed]).
  Future<void> markAllUnplayed(Podcast podcast, Iterable<Episode> episodes) =>
      _recordAll(
        podcast,
        episodes,
        (_) => (position: Duration.zero, completed: false),
      );

  /// Marks [episode] as listened to the end ("Played"), by hand.
  Future<void> markPlayed(Podcast podcast, Episode episode) => record(
    podcast,
    episode,
    completed: true,
    position: _endOf(podcast, episode),
  );

  /// Clears "Played": the episode starts over from the beginning.
  Future<void> markUnplayed(Podcast podcast, Episode episode) =>
      record(podcast, episode, position: Duration.zero);

  EpisodeProgress? progressOf(Podcast podcast, Episode episode) =>
      _entries[keyFor(podcast, episode)];

  /// Records how far playback got. The end, or the last [finishedThreshold],
  /// marks it finished; an earlier position clears that.
  Future<void> record(
    Podcast podcast,
    Episode episode, {
    required Duration position,
    bool completed = false,
    Duration? duration,
  }) async {
    final key = keyFor(podcast, episode);
    final progress = _progress(
      key,
      episode,
      completed: completed,
      duration: duration,
      position: position,
    );
    if (progress == null) return;
    _entries[key] = progress;
    notifyListeners();
    await _store.save(key, progress);
    await _evictOldest();
  }

  /// The end of [episode], where "played" puts it. Zero when its length is not
  /// known.
  Duration _endOf(Podcast podcast, Episode episode) =>
      progressOf(podcast, episode)?.duration ??
      episode.duration ??
      Duration.zero;

  /// Forgets the oldest entries past [maxEntries]. Frees 1% more, so the sort
  /// does not run at each save (every 5 s while playing).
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

  /// The new progress of [key], or null when it wouldn't change.
  EpisodeProgress? _progress(
    String key,
    Episode episode, {
    required Duration position,
    bool completed = false,
    Duration? duration,
  }) {
    final previous = _entries[key];
    final total = duration ?? previous?.duration ?? episode.duration;
    final progress = EpisodeProgress(
      completed: completed || EpisodeProgress.reachedEnd(position, total),
      duration: total,
      position: position,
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
        completed: completed,
        position: position,
      );
      if (progress != null) changed[key] = progress;
    }
    if (changed.isEmpty) return;
    _entries.addAll(changed);
    notifyListeners();
    await _store.saveAll(changed);
    await _evictOldest();
  }
}
