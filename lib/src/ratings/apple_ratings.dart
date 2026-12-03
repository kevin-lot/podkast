import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/http_client.dart';
import '../data/podcast_index_client.dart';
import '../db/database.dart';
import '../models/podcast.dart';

/// A podcast's average rating on Apple Podcasts.
@immutable
class AppleRating {
  const AppleRating({required this.average, required this.count});

  /// Out of 5.
  final double average;
  final int count;

  @override
  bool operator ==(Object other) =>
      other is AppleRating && other.average == average && other.count == count;

  @override
  int get hashCode => Object.hash(average, count);

  @override
  String toString() => 'AppleRating($average, $count)';
}

/// Reads a podcast's rating from Apple.
abstract interface class AppleRatingSource {
  /// Null when the podcast has no ratings.
  Future<AppleRating?> ratingFor(int itunesId);
}

/// Apple has no ratings API: the podcast's public page on
/// podcasts.apple.com embeds them, per country. Format unofficial: when it
/// changes, no rating shows.
class ApplePodcastsPage implements AppleRatingSource {
  ApplePodcastsPage({http.Client? httpClient, this.country = 'fr'})
    : _http = httpClient ?? newHttpClient();

  final http.Client _http;

  /// The storefront: ratings differ from one country to the next.
  final String country;

  @override
  Future<AppleRating?> ratingFor(int itunesId) async {
    final response = await _http.get(
      Uri.https('podcasts.apple.com', '/$country/podcast/id$itunesId'),
      headers: const {'User-Agent': 'Mozilla/5.0 (Podkast)'},
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Apple Podcasts page: HTTP ${response.statusCode}',
      );
    }
    return parseAppleRating(response.body, itunesId);
  }
}

/// The rating of [itunesId] in an Apple Podcasts page (other shows on the
/// page have theirs too), or null.
@visibleForTesting
AppleRating? parseAppleRating(String html, int itunesId) {
  final match = RegExp(
    '"productId":"$itunesId","ratingAverage":([0-9.]+),'
    '"totalNumberOfRatings":([0-9]+)',
  ).firstMatch(html);
  if (match == null) return null;
  final average = double.tryParse(match[1]!);
  final count = int.tryParse(match[2]!);
  if (average == null || count == null || count == 0) return null;
  return AppleRating(average: average, count: count);
}

/// Apple ratings of online podcasts, cached in the database for [maxAge].
class AppleRatings {
  AppleRatings({
    required this._db,
    required this._source,
    required this._lookup,
    DateTime Function()? clock,
    this.maxAge = const Duration(days: 3),
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final AppleRatingSource _source;
  final ItunesIdLookup _lookup;
  final DateTime Function() _clock;
  final Duration maxAge;

  /// The rating of [podcast], or null (none, local podcast, offline with
  /// nothing cached).
  Future<AppleRating?> ratingFor(Podcast podcast) async {
    if (podcast.feedUrl.isScheme('file')) return null;
    final key = podcast.feedUrl.toString();
    final cached = await (_db.select(
      _db.appleRatingCache,
    )..where((r) => r.feedUrl.equals(key))).getSingleOrNull();
    if (cached != null && _clock().difference(cached.fetchedAt) < maxAge) {
      return _ratingOf(cached);
    }
    try {
      final itunesId =
          podcast.itunesId ??
          cached?.itunesId ??
          await _lookup.itunesIdFor(podcast);
      final rating = itunesId == null
          ? null
          : await _source.ratingFor(itunesId);
      await _db
          .into(_db.appleRatingCache)
          .insertOnConflictUpdate(
            AppleRatingCacheCompanion.insert(
              feedUrl: key,
              itunesId: Value(itunesId),
              average: Value(rating?.average),
              count: Value(rating?.count),
              fetchedAt: _clock(),
            ),
          );
      return rating;
    } on Exception catch (e) {
      // Offline or Apple changed: keep the last known rating.
      debugPrint('Apple rating for ${podcast.title}: $e');
      return cached == null ? null : _ratingOf(cached);
    }
  }

  static AppleRating? _ratingOf(AppleRatingRow row) =>
      switch ((row.average, row.count)) {
        (final average?, final count?) => AppleRating(
          average: average,
          count: count,
        ),
        _ => null,
      };
}
