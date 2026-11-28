import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:drift/drift.dart';

import '../db/database.dart';
import '../models/podcast.dart';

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
    final followed = rows.map((r) => r.feedUrl);
    await _db.transaction(() async {
      await (_db.delete(_db.episodes)..where(
            (e) => e.feedUrl.isNotIn(followed) & e.feedUrl.like('file:%').not(),
          ))
          .go();
      await (_db.delete(_db.podcasts)..where(
            (p) => p.feedUrl.isNotIn(followed) & p.feedUrl.like('file:%').not(),
          ))
          .go();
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
