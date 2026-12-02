/// One-shot data step of the 8 → 9 migration: subscriptions held a JSON
/// copy of their podcast; from 9 they read its [Schema9] `podcasts` row.
library;

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../models/podcast.dart';
import '../database.steps.dart';

/// Makes sure every subscribed podcast has a row: added from the copy, or
/// completed with what it lacks (ids, artwork, link); the feed's details
/// win. Runs before the JSON column is dropped. Writes through the
/// version-9 shapes, so it keeps working whatever later versions change.
class SubscriptionsImporter {
  SubscriptionsImporter(this._db, this._schema);

  final GeneratedDatabase _db;
  final Schema9 _schema;

  Future<void> run() async {
    final rows = await _db
        .customSelect('SELECT feed_url, podcast_json FROM subscriptions')
        .get();
    for (final row in rows) {
      final url = row.read<String>('feed_url');
      final Podcast copy;
      try {
        copy = Podcast.fromJson(
          jsonDecode(row.read<String>('podcast_json')) as Map<String, Object?>,
        );
      } on FormatException catch (e) {
        await _keepTitleOnly(url, e);
        continue;
      } on TypeError catch (e) {
        // Valid JSON, not a podcast's shape.
        await _keepTitleOnly(url, e);
        continue;
      }
      await _keep(url, copy);
    }
  }

  Future<void> _keepTitleOnly(String url, Object error) {
    debugPrint('Migration 9: $url: unreadable copy, title only: $error');
    return _keep(url, Podcast(title: url, feedUrl: Uri.parse(url)));
  }

  Future<void> _keep(String url, Podcast podcast) async {
    await _db
        .into(_schema.podcasts)
        .insert(
          RawValuesInsertable({
            'feed_url': Variable(url),
            'title': Variable(podcast.title),
            'author': Variable(podcast.author),
            'description': Variable(podcast.description),
            'artwork_url': Variable(podcast.artworkUrl?.toString()),
            'link': Variable(podcast.link?.toString()),
            'podcast_index_id': Variable(podcast.id),
            'itunes_id': Variable(podcast.itunesId),
          }),
          mode: InsertMode.insertOrIgnore,
        );
    await _db.customStatement(
      'UPDATE podcasts SET '
      'artwork_url = COALESCE(artwork_url, ?), '
      'link = COALESCE(link, ?), '
      'podcast_index_id = COALESCE(podcast_index_id, ?), '
      'itunes_id = COALESCE(itunes_id, ?) '
      'WHERE feed_url = ?',
      [
        podcast.artworkUrl?.toString(),
        podcast.link?.toString(),
        podcast.id,
        podcast.itunesId,
        url,
      ],
    );
  }
}
