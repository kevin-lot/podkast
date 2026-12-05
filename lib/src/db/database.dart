import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'database.steps.dart';
import 'imports/feed_cache_importer.dart';
import 'imports/json_copies_importer.dart';
import 'imports/subscriptions_importer.dart';

part 'database.g.dart';

/// The dominant colour of each cover, the seed of its podcast's colours:
/// read from the image once, not at each start of the app.
@DataClassName('CoverColorRow')
class CoverColors extends Table {
  TextColumn get artworkUrl => text()();

  /// ARGB.
  IntColumn get seed => integer()();

  @override
  Set<Column> get primaryKey => {artworkUrl};
}

/// Podcasts the user follows ("On air").
@DataClassName('SubscriptionRow')
class Subscriptions extends Table {
  /// Its [Podcasts] row: title, artwork, ids.
  TextColumn get feedUrl => text()();
  DateTimeColumn get subscribedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {feedUrl};
}

/// Every online podcast whose feed was read (subscribed or browsed), with
/// what's needed to read it again cheaply.
@DataClassName('PodcastRow')
class Podcasts extends Table {
  TextColumn get feedUrl => text()();
  TextColumn get title => text()();
  TextColumn get author => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get artworkUrl => text().nullable()();
  TextColumn get link => text().nullable()();

  /// Podcast Index and Apple Podcasts ids, when known.
  IntColumn get podcastIndexId => integer().nullable()();
  IntColumn get itunesId => integer().nullable()();

  /// HTTP validators of the last response: the next fetch asks "changed
  /// since?" and usually gets a body-less 304.
  TextColumn get etag => text().nullable()();
  TextColumn get lastModified => text().nullable()();

  /// Last successful read of the feed (200 or 304), and last time its
  /// content changed.
  DateTimeColumn get fetchedAt => dateTime().nullable()();
  DateTimeColumn get changedAt => dateTime().nullable()();

  /// When its page was last open: episodes first seen after are "new".
  /// Null: never stored as a feed of its own (nothing is new).
  DateTimeColumn get seenAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {feedUrl};
}

/// The episodes of the [Podcasts], merged from each read of their feed.
/// See the README, "Episodes in the database".
@DataClassName('EpisodeRow')
@TableIndex(name: 'episodes_by_feed', columns: {#feedUrl, #publishedAt})
class Episodes extends Table {
  /// `feedUrl#guid`: the key of [EpisodeProgressEntries] and [Downloads].
  TextColumn get episodeKey => text()();
  TextColumn get feedUrl => text()();

  /// Identifier within the feed: `<guid>`, else computed (`h1:`).
  TextColumn get guid => text()();
  TextColumn get title => text()();
  TextColumn get audioUrl => text()();
  TextColumn get mimeType => text().nullable()();
  IntColumn get sizeInBytes => integer().nullable()();

  /// In full (show notes, HTML).
  TextColumn get description => text().nullable()();
  DateTimeColumn get publishedAt => dateTime().nullable()();
  IntColumn get durationMs => integer().nullable()();
  TextColumn get imageUrl => text().nullable()();
  TextColumn get link => text().nullable()();

  /// Place in the last read of the feed (0 = first): orders undated
  /// episodes.
  IntColumn get feedOrder => integer()();

  /// When the episode first appeared: what makes it "new".
  DateTimeColumn get firstSeenAt => dateTime()();

  /// Gone from the feed, kept because it's in use (progress, download,
  /// queue). Null while in the feed.
  DateTimeColumn get removedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {episodeKey};
}

/// The last "Trending" list of Podcast Index, in order: Find podcasts shows
/// it at once, even offline, then refreshes it.
@DataClassName('TrendingRow')
class TrendingPodcasts extends Table {
  @override
  String get tableName => 'trending';

  /// 0 = first.
  IntColumn get position => integer()();

  /// `Podcast.toJson()`.
  TextColumn get podcastJson => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {position};
}

/// What the last scan of the podcasts folder read from each audio file
/// (one per local episode), so the next scan reads only new or changed
/// files. The rest of the file's data is its [Episodes] row.
@DataClassName('LocalFileRow')
class LocalFiles extends Table {
  /// The episode's `feedUrl#guid` (its guid is the file path).
  TextColumn get episodeKey => text()();
  TextColumn get feedUrl => text()();

  /// The file's identity: rescanned when either changes.
  IntColumn get sizeInBytes => integer()();
  IntColumn get modifiedMs => integer()();

  /// From the tags: the show's author is the most common one.
  TextColumn get artist => text().nullable()();

  @override
  Set<Column> get primaryKey => {episodeKey};
}

enum DownloadStatus { downloading, done, failed }

/// Episodes saved for offline listening. The episode and its podcast are
/// their [Episodes] and [Podcasts] rows, kept while downloaded.
@DataClassName('DownloadRow')
class Downloads extends Table {
  /// `ListeningHistory.keyFor(podcast, episode)`: its [Episodes] row.
  TextColumn get episodeKey => text()();
  TextColumn get filePath => text()();
  IntColumn get status => intEnum<DownloadStatus>()();
  IntColumn get receivedBytes => integer().withDefault(const Constant(0))();
  IntColumn get totalBytes => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {episodeKey};
}

/// Episodes to play after the current one, in order: their [Episodes]
/// rows, kept while queued.
@DataClassName('QueueRow')
class QueueItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get position => integer()();
  TextColumn get episodeKey => text()();
}

/// The episode loaded in the player when the app last ran (one row), so
/// the mini player can offer to resume it.
@DataClassName('CurrentEpisodeRow')
class CurrentEpisode extends Table {
  IntColumn get id => integer().withDefault(const Constant(0))();

  /// Its [Episodes] row, kept while in the player.
  TextColumn get episodeKey => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// How far the user got in each episode (online or local).
@DataClassName('EpisodeProgressRow')
class EpisodeProgressEntries extends Table {
  @override
  String get tableName => 'episode_progress';

  /// `ListeningHistory.keyFor(podcast, episode)`.
  TextColumn get episodeKey => text()();
  IntColumn get positionMs => integer()();
  IntColumn get durationMs => integer().nullable()();

  /// Listened to the end ("Played"). Cleared when started again.
  BoolColumn get finished => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column> get primaryKey => {episodeKey};
}

/// Apple Podcasts ratings (France), refreshed every few days. A row with no
/// rating means Apple has none (or doesn't know the podcast).
@DataClassName('AppleRatingRow')
class AppleRatingCache extends Table {
  @override
  String get tableName => 'apple_ratings';

  TextColumn get feedUrl => text()();
  IntColumn get itunesId => integer().nullable()();
  RealColumn get average => real().nullable()();
  IntColumn get count => integer().nullable()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {feedUrl};
}

@DriftDatabase(
  tables: [
    Subscriptions,
    Podcasts,
    Episodes,
    Downloads,
    QueueItems,
    CurrentEpisode,
    EpisodeProgressEntries,
    AppleRatingCache,
    CoverColors,
    TrendingPodcasts,
    LocalFiles,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// The app database, in the app's private data directory
  /// (`~/.local/share/me.kevinlot.podkast` on Linux).
  factory AppDatabase.open() => AppDatabase(
    driftDatabase(
      name: 'podkast',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    ),
  );

  /// Schema history: `drift_schemas/` holds a snapshot of every version,
  /// `database.steps.dart` one typed step per upgrade, and
  /// `test/drift/podkast/` tests every path between versions. To change the
  /// schema: edit the tables, bump this, run
  /// `dart run drift_dev make-migrations`, then write the new step below.
  ///
  /// 3: the oldest version still installed (Linux, the phone).
  /// 4: Apple ratings cache.
  /// 5: feeds as [Podcasts] and [Episodes] rows, instead of their XML
  ///    (imported by [FeedCacheImporter]); [TrendingPodcasts].
  /// 6: podcasts of the device folder as rows too (`file:` feed URLs, filled
  ///    by the first scan), with [LocalFiles].
  /// 7: the queue, the player's episode and downloads point at [Episodes]
  ///    rows (`episode_key`) instead of holding JSON copies.
  /// 8: [Podcasts.seenAt], for new episodes.
  /// 9: [Subscriptions] read their podcast from its [Podcasts] row, not a
  ///    JSON copy.
  /// 10: [CoverColors].
  @override
  int get schemaVersion => 10;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: stepByStep(
      from3To4: (m, schema) async {
        await m.createTable(schema.appleRatings);
      },
      from4To5: (m, schema) async {
        await m.createTable(schema.podcasts);
        await m.createTable(schema.episodes);
        await m.create(schema.episodesByFeed);
        await m.createTable(schema.trending);
        await FeedCacheImporter(m.database, schema).run();
        await m.deleteTable('feed_cache');
      },
      from5To6: (m, schema) async {
        await m.createTable(schema.localFiles);
      },
      from6To7: (m, schema) async {
        await JsonCopiesImporter(
          m.database,
          schema,
          now: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ).run();
        // `feed_url#guid`, as `episodeKey` builds it.
        const key = CustomExpression<String>(
          "json_extract(podcast_json, '\$.feedUrl') || '#' || "
          "json_extract(episode_json, '\$.guid')",
        );
        await m.alterTable(
          TableMigration(
            schema.queueItems,
            columnTransformer: {schema.queueItems.episodeKey: key},
            newColumns: [schema.queueItems.episodeKey],
          ),
        );
        await m.alterTable(
          TableMigration(
            schema.currentEpisode,
            columnTransformer: {schema.currentEpisode.episodeKey: key},
            newColumns: [schema.currentEpisode.episodeKey],
          ),
        );
        // Its key was there already: the JSON columns just go.
        await m.alterTable(TableMigration(schema.downloads));
      },
      from7To8: (m, schema) async {
        await m.addColumn(schema.podcasts, schema.podcasts.seenAt);
        // Nothing is new yet: from now on.
        await m.database.customStatement(
          "UPDATE podcasts SET seen_at = CAST(strftime('%s', 'now') AS INTEGER) "
          "WHERE feed_url NOT LIKE 'file:%'",
        );
      },
      from8To9: (m, schema) async {
        await SubscriptionsImporter(m.database, schema).run();
        await m.alterTable(TableMigration(schema.subscriptions));
      },
      from9To10: (m, schema) async {
        await m.createTable(schema.coverColors);
      },
    ),
  );
}
