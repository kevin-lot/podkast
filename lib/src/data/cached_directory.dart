import 'dart:async';

import '../models/podcast.dart';
import 'podcast_index_client.dart';

/// Keeps directory answers a while, so going back or typing again does not
/// ask again. Failures and [PartialResults] are not kept.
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

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) => _cached(
    'search:${_normalize(term)}:$max',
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
    // Don't keep failures or partial results: the next call asks again.
    void forget() {
      if (identical(_entries[key]?.$2, future)) _entries.remove(key);
    }

    unawaited(
      future.then((podcasts) {
        if (podcasts is PartialResults) forget();
      }, onError: (Object _) => forget()),
    );
    return future;
  }

  /// Names ignore case, but the path of an address does not.
  static String _normalize(String term) {
    final text = term.trim();
    return text.contains('/') ? text : text.toLowerCase();
  }
}
