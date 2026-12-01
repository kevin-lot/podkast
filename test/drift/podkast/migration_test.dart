// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:podkast/src/db/database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;
import 'generated/schema_v6.dart' as v6;
import 'generated/schema_v7.dart' as v7;
import 'generated/schema_v8.dart' as v8;
import 'generated/schema_v9.dart' as v9;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  test('3 to 4 keeps subscriptions and listening progress', () async {
    final subscription = v3.SubscriptionsData(
      feedUrl: 'https://example.com/dart.xml',
      podcastJson: '{"title":"Dart Weekly"}',
      // Raw SQL values: seconds since 1970, booleans as 0/1.
      subscribedAt: 1793491200,
    );
    const progress = v3.EpisodeProgressData(
      episodeKey: 'https://example.com/dart.xml#1',
      positionMs: 60000,
      durationMs: 120000,
      finished: 0,
      updatedAtMs: 1,
    );
    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.subscriptions, subscription);
        batch.insert(oldDb.episodeProgress, progress);
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.subscriptions).get(), [
          v4.SubscriptionsData(
            feedUrl: subscription.feedUrl,
            podcastJson: subscription.podcastJson,
            subscribedAt: subscription.subscribedAt,
          ),
        ]);
        expect(await newDb.select(newDb.episodeProgress).get(), [
          const v4.EpisodeProgressData(
            episodeKey: 'https://example.com/dart.xml#1',
            positionMs: 60000,
            durationMs: 120000,
            finished: 0,
            updatedAtMs: 1,
          ),
        ]);
        expect(await newDb.select(newDb.appleRatings).get(), isEmpty);
      },
    );
  });

  test('4 to 5 turns saved feeds into podcasts and episodes', () async {
    const feedUrl = 'https://example.com/dart.xml';
    const xml = '''<?xml version="1.0"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Dart Weekly</title>
    <itunes:author>Bob</itunes:author>
    <item>
      <title>Null safety</title>
      <guid>ep-1</guid>
      <pubDate>Fri, 20 Nov 2026 12:00:00 GMT</pubDate>
      <itunes:duration>42:00</itunes:duration>
      <description>Show notes, &lt;b&gt;in full&lt;/b&gt;.</description>
      <enclosure url="https://example.com/1.mp3" type="audio/mpeg"/>
    </item>
    <item>
      <title>No guid</title>
      <enclosure url="https://example.com/2.mp3" type="audio/mpeg"/>
    </item>
  </channel>
</rss>''';
    const savedAt = 1795000000; // Seconds.

    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 5,
      createOld: v4.DatabaseAtV4.new,
      createNew: v5.DatabaseAtV5.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(
            oldDb.subscriptions,
            const v4.SubscriptionsData(
              feedUrl: feedUrl,
              podcastJson:
                  '{"title":"Dart Weekly","feedUrl":"$feedUrl",'
                  '"id":7,"itunesId":42}',
              subscribedAt: savedAt,
            ),
          )
          ..insert(
            oldDb.feedCache,
            const v4.FeedCacheData(
              feedUrl: feedUrl,
              xml: xml,
              fetchedAt: savedAt,
            ),
          )
          // A copy that no longer parses is skipped, not fatal.
          ..insert(
            oldDb.feedCache,
            const v4.FeedCacheData(
              feedUrl: 'https://example.com/broken.xml',
              xml: '<html>',
              fetchedAt: savedAt,
            ),
          );
      },
      validateItems: (newDb) async {
        final podcasts = await newDb.select(newDb.podcasts).get();
        expect(podcasts, hasLength(1));
        final podcast = podcasts.single;
        expect(podcast.title, 'Dart Weekly');
        expect(podcast.author, 'Bob');
        expect(podcast.podcastIndexId, 7);
        expect(podcast.itunesId, 42);
        expect(podcast.fetchedAt, savedAt);
        expect(podcast.etag, isNull);

        final episodes = await (newDb.select(
          newDb.episodes,
        )..orderBy([(e) => OrderingTerm(expression: e.feedOrder)])).get();
        expect(episodes.map((e) => e.title), ['Null safety', 'No guid']);
        final first = episodes.first;
        expect(first.episodeKey, '$feedUrl#ep-1');
        expect(first.guid, 'ep-1');
        expect(first.durationMs, 42 * 60 * 1000);
        expect(
          first.publishedAt,
          DateTime.utc(2026, 11, 20, 12).millisecondsSinceEpoch ~/ 1000,
        );
        expect(first.description, 'Show notes, <b>in full</b>.');
        expect(first.firstSeenAt, savedAt);
        expect(first.removedAt, isNull);
        expect(episodes.last.guid, startsWith('h1:'));
      },
    );
  });

  test('6 to 7 points the queue, the player and downloads at episode '
      'rows, kept or added', () async {
    const feedUrl = 'https://example.com/dart.xml';
    const podcastJson =
        '{"title":"Dart Weekly","feedUrl":"$feedUrl","id":7,"itunesId":42}';
    String episodeJson(String guid) =>
        '{"guid":"$guid","title":"Copy of $guid",'
        '"audioUrl":"https://example.com/$guid.mp3",'
        '"publishedAt":"2026-11-20T12:00:00.000Z","durationMs":60000}';

    await verifier.testWithDataIntegrity(
      oldVersion: 6,
      newVersion: 7,
      createOld: v6.DatabaseAtV6.new,
      createNew: v7.DatabaseAtV7.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(
            oldDb.podcasts,
            const v6.PodcastsData(feedUrl: feedUrl, title: 'Dart Weekly'),
          )
          // Stored: its row wins over the copy.
          ..insert(
            oldDb.episodes,
            const v6.EpisodesData(
              episodeKey: '$feedUrl#a',
              feedUrl: feedUrl,
              guid: 'a',
              title: 'Stored a',
              audioUrl: 'https://example.com/a.mp3',
              feedOrder: 0,
              firstSeenAt: 1,
            ),
          )
          ..insert(
            oldDb.queueItems,
            v6.QueueItemsData(
              id: 1,
              position: 0,
              podcastJson: podcastJson,
              episodeJson: episodeJson('a'),
            ),
          )
          // Gone from the database: added from the copy.
          ..insert(
            oldDb.queueItems,
            v6.QueueItemsData(
              id: 2,
              position: 1,
              podcastJson: podcastJson,
              episodeJson: episodeJson('b'),
            ),
          )
          ..insert(
            oldDb.currentEpisode,
            v6.CurrentEpisodeData(
              id: 0,
              podcastJson: podcastJson,
              episodeJson: episodeJson('c'),
            ),
          )
          // A podcast no longer stored at all (unsubscribed).
          ..insert(
            oldDb.downloads,
            v6.DownloadsData(
              episodeKey: 'https://other.org/feed#d',
              podcastJson:
                  '{"title":"Other","feedUrl":"https://other.org/feed"}',
              episodeJson: episodeJson('d'),
              filePath: '/downloads/d.mp3',
              status: 1,
              receivedBytes: 10,
              createdAt: 5,
            ),
          );
      },
      validateItems: (newDb) async {
        final queue = await (newDb.select(
          newDb.queueItems,
        )..orderBy([(q) => OrderingTerm(expression: q.position)])).get();
        expect(queue.map((q) => q.episodeKey), ['$feedUrl#a', '$feedUrl#b']);
        expect(
          (await newDb.select(newDb.currentEpisode).getSingle()).episodeKey,
          '$feedUrl#c',
        );
        final download = await newDb.select(newDb.downloads).getSingle();
        expect(download.episodeKey, 'https://other.org/feed#d');
        expect(download.filePath, '/downloads/d.mp3');

        final episodes = {
          for (final e in await newDb.select(newDb.episodes).get())
            e.episodeKey: e,
        };
        expect(episodes['$feedUrl#a']!.title, 'Stored a');
        expect(episodes['$feedUrl#b']!.title, 'Copy of b');
        expect(episodes['$feedUrl#b']!.durationMs, 60000);
        expect(episodes['$feedUrl#b']!.publishedAt, 1795176000);
        expect(episodes['$feedUrl#c'], isNotNull);
        expect(episodes['https://other.org/feed#d']!.title, 'Copy of d');
        final podcasts = await newDb.select(newDb.podcasts).get();
        expect(
          podcasts.map((p) => p.title),
          unorderedEquals(['Dart Weekly', 'Other']),
        );
      },
    );
  });

  test('7 to 8: online podcasts seen now (nothing new yet), local ones '
      'never', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 7,
      newVersion: 8,
      createOld: v7.DatabaseAtV7.new,
      createNew: v8.DatabaseAtV8.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(
            oldDb.podcasts,
            const v7.PodcastsData(
              feedUrl: 'https://example.com/dart.xml',
              title: 'Dart Weekly',
            ),
          )
          ..insert(
            oldDb.podcasts,
            const v7.PodcastsData(
              feedUrl: 'file:///music/Podcasts/Show',
              title: 'Show',
            ),
          );
      },
      validateItems: (newDb) async {
        final seen = {
          for (final p in await newDb.select(newDb.podcasts).get())
            p.feedUrl: p.seenAt,
        };
        expect(seen['https://example.com/dart.xml'], isNotNull);
        expect(seen['file:///music/Podcasts/Show'], isNull);
      },
    );
  });

  test('8 to 9: subscriptions read their podcast row, added or completed '
      'from the copy', () async {
    const stored = 'https://example.com/dart.xml';
    const missing = 'https://example.com/imported.xml';
    await verifier.testWithDataIntegrity(
      oldVersion: 8,
      newVersion: 9,
      createOld: v8.DatabaseAtV8.new,
      createNew: v9.DatabaseAtV9.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch
          ..insert(
            oldDb.podcasts,
            const v8.PodcastsData(feedUrl: stored, title: 'From the feed'),
          )
          ..insert(
            oldDb.subscriptions,
            const v8.SubscriptionsData(
              feedUrl: stored,
              podcastJson:
                  '{"title":"Copy","feedUrl":"$stored","id":7,'
                  '"artworkUrl":"https://example.com/art.jpg"}',
              subscribedAt: 1,
            ),
          )
          ..insert(
            oldDb.subscriptions,
            const v8.SubscriptionsData(
              feedUrl: missing,
              podcastJson: '{"title":"Imported","feedUrl":"$missing"}',
              subscribedAt: 2,
            ),
          );
      },
      validateItems: (newDb) async {
        final podcasts = {
          for (final p in await newDb.select(newDb.podcasts).get())
            p.feedUrl: p,
        };
        expect(podcasts[stored]!.title, 'From the feed');
        expect(podcasts[stored]!.podcastIndexId, 7);
        expect(podcasts[stored]!.artworkUrl, 'https://example.com/art.jpg');
        expect(podcasts[missing]!.title, 'Imported');
        expect(
          (await newDb.select(newDb.subscriptions).get()).map((s) => s.feedUrl),
          unorderedEquals([stored, missing]),
        );
      },
    );
  });
}
