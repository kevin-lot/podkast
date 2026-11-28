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
}
