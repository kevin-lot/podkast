import '../models/podcast.dart';
import 'podcast_index_client.dart';

/// Remembers directory answers for a while, so going back and forth between
/// screens or retyping a query doesn't hit Podcast Index again.
///
/// Identical requests in flight are shared; failures are not cached.
class CachedPodcastDirectory implements PodcastDirectory {
  CachedPodcastDirectory(
    this._inner, {
    this.ttl = const Duration(minutes: 10),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final PodcastDirectory _inner;
  final Duration ttl;
  final DateTime Function() _clock;
  final Map<String, (DateTime, Future<List<Podcast>>)> _entries = {};

  /// Forgets every answer: the next requests go to the directory (a
  /// Podcast Index key just added or changed).
  void clear() => _entries.clear();

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) => _cached(
    'search:${term.trim().toLowerCase()}:$max',
    () => _inner.search(term, max: max),
  );

  @override
  Future<List<Podcast>> trending({int max = 30}) =>
      _cached('trending:$max', () => _inner.trending(max: max));

  Future<List<Podcast>> _cached(
    String key,
    Future<List<Podcast>> Function() load,
  ) {
    final now = _clock();
    final entry = _entries[key];
    if (entry != null && now.difference(entry.$1) < ttl) return entry.$2;

    final future = load();
    _entries[key] = (now, future);
    // Don't keep failures: the next call retries.
    future.catchError((Object _) {
      if (identical(_entries[key]?.$2, future)) _entries.remove(key);
      return const <Podcast>[];
    });
    return future;
  }
}
