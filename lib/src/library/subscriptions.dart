import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:drift/drift.dart';

import '../db/database.dart';
import '../models/podcast.dart';
import 'stored_feeds.dart';

/// The podcasts the user subscribed to, kept in memory and in the database.
///
/// Reads are synchronous so tiles and buttons render without awaiting.
class SubscriptionStore extends ChangeNotifier {
  SubscriptionStore(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final Map<Uri, Podcast> _byFeed = {};

  /// Subscribed podcasts, by title.
  List<Podcast> get podcasts => _byFeed.values.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  bool isSubscribed(Uri feedUrl) => _byFeed.containsKey(feedUrl);

  /// Loads subscriptions and drops stored feeds nobody follows anymore;
  /// then follows their [Podcasts] rows, so a feed's new title or artwork
  /// shows at once.
  Future<void> load() async {
    final rows = await _subscribed().get();
    _byFeed
      ..clear()
      ..addEntries(rows.map((p) => MapEntry(p.feedUrl, p)));
    // Feeds only browsed (Find podcasts) are forgotten at startup; the
    // device folder's shows (`file:`) are the local library's.
    // What the queue, the player or a download points at stays.
    final followed = [
      for (final podcast in rows) Variable<String>(podcast.feedUrl.toString()),
    ];
    final marks = List.filled(followed.length, '?').join(', ');
    final notFollowed = followed.isEmpty
        ? "feed_url NOT LIKE 'file:%'"
        : "feed_url NOT IN ($marks) AND feed_url NOT LIKE 'file:%'";
    await _db.transaction(() async {
      await _db.customUpdate(
        'DELETE FROM episodes WHERE $notFollowed '
        'AND episode_key NOT IN (${StoredFeeds.inUseKeysSql})',
        variables: followed,
        updates: {_db.episodes},
        updateKind: UpdateKind.delete,
      );
      await _db.customUpdate(
        'DELETE FROM podcasts WHERE $notFollowed '
        'AND feed_url NOT IN (SELECT feed_url FROM episodes)',
        variables: followed,
        updates: {_db.podcasts},
        updateKind: UpdateKind.delete,
      );
    });
    notifyListeners();
    await _details?.cancel();
    _details = _subscribed().watch().listen(_update);
  }

  StreamSubscription<List<Podcast>>? _details;

  /// The subscribed podcasts, from their [Podcasts] rows.
  Selectable<Podcast> _subscribed() => (_db.select(_db.podcasts).join([
    innerJoin(
      _db.subscriptions,
      _db.subscriptions.feedUrl.equalsExp(_db.podcasts.feedUrl),
    ),
  ])).map((row) => StoredFeeds.podcastOf(row.readTable(_db.podcasts)));

  /// New details of subscribed podcasts. Who's subscribed is only changed
  /// by [subscribe] and [unsubscribe]: a late read can't undo them.
  void _update(List<Podcast> rows) {
    var changed = false;
    for (final podcast in rows) {
      final known = _byFeed[podcast.feedUrl];
      if (known == null || _same(known, podcast)) continue;
      _byFeed[podcast.feedUrl] = podcast;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  static bool _same(Podcast a, Podcast b) =>
      a.title == b.title &&
      a.author == b.author &&
      a.artworkUrl == b.artworkUrl &&
      a.id == b.id &&
      a.itunesId == b.itunesId;

  /// Subscribes to [podcast]: its [Podcasts] row (added, or completed with
  /// what's known here, e.g. ids from a directory), and the subscription.
  Future<void> subscribe(Podcast podcast) async {
    _byFeed.putIfAbsent(podcast.feedUrl, () => podcast);
    notifyListeners();
    await _db.transaction(() async {
      await StoredFeeds(_db).keepPodcast(podcast);
      await _db
          .into(_db.subscriptions)
          .insertOnConflictUpdate(
            SubscriptionsCompanion.insert(
              feedUrl: podcast.feedUrl.toString(),
              subscribedAt: _clock(),
            ),
          );
    });
  }

  @override
  void dispose() {
    unawaited(_details?.cancel());
    super.dispose();
  }

  /// Unsubscribes. The stored feed stays until the next start, like a
  /// browsed one (an open page keeps its episodes); listening progress and
  /// downloads are kept.
  Future<void> unsubscribe(Uri feedUrl) async {
    if (_byFeed.remove(feedUrl) == null) return;
    notifyListeners();
    final url = feedUrl.toString();
    await (_db.delete(
      _db.subscriptions,
    )..where((s) => s.feedUrl.equals(url))).go();
  }
}
