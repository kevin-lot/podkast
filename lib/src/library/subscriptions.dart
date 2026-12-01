import 'dart:convert';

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

  /// Loads subscriptions and drops stored feeds nobody follows anymore.
  Future<void> load() async {
    final rows = await _db.select(_db.subscriptions).get();
    _byFeed
      ..clear()
      ..addEntries(
        rows.map((row) {
          final podcast = Podcast.fromJson(
            jsonDecode(row.podcastJson) as Map<String, Object?>,
          );
          return MapEntry(podcast.feedUrl, podcast);
        }),
      );
    // Feeds only browsed (Find podcasts) are forgotten at startup; the
    // device folder's shows (`file:`) are the local library's.
    // What the queue, the player or a download points at stays.
    final followed = [for (final row in rows) Variable<String>(row.feedUrl)];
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
  }

  Future<void> subscribe(Podcast podcast) async {
    _byFeed[podcast.feedUrl] = podcast;
    notifyListeners();
    await _db
        .into(_db.subscriptions)
        .insertOnConflictUpdate(
          SubscriptionsCompanion.insert(
            feedUrl: podcast.feedUrl.toString(),
            podcastJson: jsonEncode(podcast.toJson()),
            subscribedAt: _clock(),
          ),
        );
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
