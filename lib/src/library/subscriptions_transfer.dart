/// Exporting and importing the subscriptions as OPML: see
/// [exportSubscriptions] and [importSubscriptions].
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/podcast.dart';
import 'feed_repository.dart';
import 'opml.dart';
import 'subscriptions.dart';

/// Writes the subscriptions to `podkast-subscriptions-<yyyy-mm-dd>.opml` in
/// [folder]. Device folder shows are not subscriptions: they stay out.
Future<File> exportSubscriptions(
  SubscriptionStore subscriptions,
  String folder, {
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final day =
      '${at.year.toString().padLeft(4, '0')}-'
      '${at.month.toString().padLeft(2, '0')}-'
      '${at.day.toString().padLeft(2, '0')}';
  final file = File('$folder/podkast-subscriptions-$day.opml');
  await file.parent.create(recursive: true);
  return file.writeAsString(writeOpml(subscriptions.podcasts, now: at));
}

/// Subscribes to the new feeds of [opml], then reads them in the background
/// for artwork and episodes. Throws a [FormatException] when not OPML.
Future<({int added, int already})> importSubscriptions(
  String opml,
  SubscriptionStore subscriptions,
  FeedRepository feeds,
) async {
  final listed = readOpml(opml);
  final added = [
    for (final podcast in listed)
      if (!subscriptions.isSubscribed(podcast.feedUrl)) podcast,
  ];
  for (final podcast in added) {
    await subscriptions.subscribe(podcast);
  }
  unawaited(_completeFromFeeds(added, feeds));
  return (added: added.length, already: listed.length - added.length);
}

/// An OPML file names only a feed and a title. Reading the feed fills the
/// podcast's row, which the subscription shows.
Future<void> _completeFromFeeds(
  List<Podcast> added,
  FeedRepository feeds,
) async {
  await feeds.refreshAll(added);
  debugPrint('Imported ${added.length} subscriptions');
}
