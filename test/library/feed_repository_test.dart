import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/data/rss_feed.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/feed_repository.dart';
import 'package:podkast/src/library/subscriptions.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';

import '../support/fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late FakeFeedFetcher network;
  var now = DateTime.utc(2026, 11, 26, 9);

  FeedRepository repository() =>
      FeedRepository(db: db, fetcher: network, clock: () => now);

  Future<List<EpisodeRow>> rows() => db.select(db.episodes).get();

  EpisodeRow rowOf(List<EpisodeRow> all, Episode episode) =>
      all.singleWhere((r) => r.guid == episode.guid);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    network = FakeFeedFetcher(etag: '"v1"');
    now = DateTime.utc(2026, 11, 26, 9);
  });
  tearDown(() => db.close());

  test('nothing stored before the first read, then the feed', () async {
    final repo = repository();
    expect(await repo.read(dartPodcast.feedUrl), isNull);

    await repo.refresh(dartPodcast);
    final feed = (await repo.read(dartPodcast.feedUrl))!;
    expect(feed.podcast.title, 'Dart Weekly');
    expect(feed.episodes.map((e) => e.title), [
      'Null safety deep dive',
      'Records and patterns',
    ]);
    expect(feed.episodes.first.duration, const Duration(minutes: 42));
    expect(feed.episodes.first.publishedAt, nullSafetyEpisode.publishedAt);
    expect(feed.cachedAt!.toUtc(), now);
  });

  test('watch shows what is stored, then every change', () async {
    final repo = repository();
    final seen = <int?>[];
    final subscription = repo
        .watch(dartPodcast)
        .listen((feed) => seen.add(feed?.episodes.length));
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(seen, [null]);

    await repo.refresh(dartPodcast);
    await pumpEventQueue();
    expect(seen.last, 2);
  });

  test('watch stays quiet when another feed is refreshed', () async {
    final repo = repository();
    await repo.refresh(dartPodcast);
    var seen = 0;
    final subscription = repo.watch(dartPodcast).listen((_) => seen++);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(seen, 1);

    await repo.refresh(
      Podcast(title: 'Other', feedUrl: Uri.parse('https://x/other.xml')),
    );
    await pumpEventQueue();
    expect(seen, 1);

    // Its own refresh, even unchanged (a 304), shows: "saved at" moves.
    now = now.add(const Duration(hours: 2));
    await repo.refresh(dartPodcast);
    await pumpEventQueue();
    expect(seen, 2);
  });

  group('when to download', () {
    test('on open, only when older than an hour', () async {
      final repo = repository();
      await repo.refresh(dartPodcast);
      now = now.add(const Duration(minutes: 59));
      await repo.refresh(dartPodcast);
      expect(network.requests, hasLength(1));

      now = now.add(const Duration(minutes: 2));
      await repo.refresh(dartPodcast);
      expect(network.requests, hasLength(2));
    });

    test('a pull always downloads', () async {
      final repo = repository();
      await repo.refresh(dartPodcast);
      await repo.refresh(dartPodcast, force: true);
      expect(network.requests, hasLength(2));
    });

    test('at start, subscriptions older than 6 hours, 4 at a time', () async {
      final podcasts = [
        for (var i = 0; i < 10; i++)
          Podcast(title: 'P$i', feedUrl: Uri.parse('https://x/$i.xml')),
      ];
      final gate = Completer<void>();
      var running = 0, maxRunning = 0;
      final slow = _GatedFetcher(
        network,
        gate.future,
        onStart: () {
          maxRunning = (++running) > maxRunning ? running : maxRunning;
        },
        onEnd: () => running--,
      );
      final repo = FeedRepository(db: db, fetcher: slow, clock: () => now);

      // Two are fresh (read 5 hours ago): skipped.
      final early = FeedRepository(db: db, fetcher: network, clock: () => now);
      await early.refresh(podcasts[0]);
      await early.refresh(podcasts[1]);
      now = now.add(const Duration(hours: 5));

      final done = repo.refreshStale(podcasts);
      await pumpEventQueue();
      expect(maxRunning, 4);
      gate.complete();
      await done;
      expect(slow.started, 8);
    });

    test('concurrent refreshes of one feed share one download', () async {
      final repo = repository();
      await Future.wait([
        repo.refresh(dartPodcast, force: true),
        repo.refresh(dartPodcast, force: true),
      ]);
      expect(network.requests, hasLength(1));
    });

    test('sends the ETag back; 304 only touches the read time', () async {
      final repo = repository();
      await repo.refresh(dartPodcast);
      final before = await rows();

      now = now.add(const Duration(hours: 2));
      await repo.refresh(dartPodcast);
      expect(network.requests.last.$2, '"v1"');
      expect(await rows(), before);
      final podcast = await db.select(db.podcasts).getSingle();
      expect(podcast.fetchedAt!.toUtc(), now);
      expect(podcast.changedAt!.toUtc(), isNot(now));
    });

    test('offline: throws, what is stored stays', () async {
      final repo = repository();
      await repo.refresh(dartPodcast);
      network.offline = true;
      await expectLater(
        repo.refresh(dartPodcast, force: true),
        throwsA(isA<SocketException>()),
      );
      expect(await rows(), hasLength(2));
    });
  });

  group('merge rules', () {
    final newEpisode = Episode(
      guid: 'new',
      title: 'Macros',
      audioUrl: Uri.parse('https://example.com/new.mp3'),
      publishedAt: DateTime.utc(2026, 11, 27),
    );

    void serve(List<Episode> episodes) {
      network
        ..etag = null
        ..feed = PodcastFeed(podcast: dartPodcast, episodes: episodes);
    }

    test(
      'new episodes are added, first seen now; others keep theirs',
      () async {
        final repo = repository();
        await repo.refresh(dartPodcast);
        final firstRead = now;

        now = now.add(const Duration(days: 1));
        serve([newEpisode, nullSafetyEpisode, olderEpisode]);
        await repo.refresh(dartPodcast, force: true);

        final all = await rows();
        expect(rowOf(all, newEpisode).firstSeenAt.toUtc(), now);
        expect(rowOf(all, olderEpisode).firstSeenAt.toUtc(), firstRead);
        final podcast = await db.select(db.podcasts).getSingle();
        expect(podcast.changedAt!.toUtc(), now);
      },
    );

    test('changed episodes are updated in place', () async {
      final repo = repository();
      await repo.refresh(dartPodcast);
      final firstRead = now;
      now = now.add(const Duration(days: 1));
      serve([nullSafetyEpisode.withTitle('Null safety, fixed'), olderEpisode]);
      await repo.refresh(dartPodcast, force: true);

      final row = rowOf(await rows(), nullSafetyEpisode);
      expect(row.title, 'Null safety, fixed');
      expect(row.firstSeenAt.toUtc(), firstRead);
    });

    test('gone from the feed: deleted unless in use, then marked', () async {
      final repo = repository();
      serve([newEpisode, nullSafetyEpisode, olderEpisode]);
      await repo.refresh(dartPodcast);
      // Only the older one is in use (listening progress).
      await db
          .into(db.episodeProgressEntries)
          .insert(
            EpisodeProgressEntriesCompanion.insert(
              episodeKey: episodeKey(dartPodcast.feedUrl, olderEpisode.guid),
              positionMs: 60000,
              updatedAtMs: 1,
            ),
          );

      now = now.add(const Duration(days: 1));
      serve([newEpisode]);
      await repo.refresh(dartPodcast, force: true);

      final all = await rows();
      expect(all.map((r) => r.guid), unorderedEquals(['new', '0']));
      expect(rowOf(all, olderEpisode).removedAt!.toUtc(), now);
      expect(rowOf(all, newEpisode).removedAt, isNull);
      // Still listed: it's in use.
      final feed = (await repo.read(dartPodcast.feedUrl))!;
      expect(feed.episodes.map((e) => e.guid), ['new', '0']);

      // Back in the feed: no longer marked.
      serve([newEpisode, olderEpisode]);
      await repo.refresh(dartPodcast, force: true);
      expect(rowOf(await rows(), olderEpisode).removedAt, isNull);
    });

    test('in use also means downloaded, queued or in the player', () async {
      final repo = repository();
      final a = newEpisode;
      final b = nullSafetyEpisode;
      final c = olderEpisode;
      serve([a, b, c]);
      await repo.refresh(dartPodcast);
      await db
          .into(db.downloads)
          .insert(
            DownloadsCompanion.insert(
              episodeKey: episodeKey(dartPodcast.feedUrl, a.guid),
              filePath: '/tmp/a.mp3',
              status: DownloadStatus.done,
              createdAt: now,
            ),
          );
      await db
          .into(db.queueItems)
          .insert(
            QueueItemsCompanion.insert(
              position: 0,
              episodeKey: episodeKey(dartPodcast.feedUrl, b.guid),
            ),
          );
      await db
          .into(db.currentEpisode)
          .insert(
            CurrentEpisodeCompanion.insert(
              id: const Value(0),
              episodeKey: episodeKey(dartPodcast.feedUrl, c.guid),
            ),
          );

      serve(const []);
      await repo.refresh(dartPodcast, force: true);
      expect(await rows(), hasLength(3));
      expect((await rows()).every((r) => r.removedAt != null), isTrue);
    });

    test('a broken document changes nothing', () async {
      final repo = repository();
      await repo.refresh(dartPodcast);
      final broken = FeedRepository(
        db: db,
        fetcher: _ThrowingFetcher(const FeedException('Invalid XML')),
        clock: () => now,
      );
      await expectLater(
        broken.refresh(dartPodcast, force: true),
        throwsA(isA<FeedException>()),
      );
      expect(await rows(), hasLength(2));
    });

    test('keeps the ids the directory knew', () async {
      final repo = repository();
      await repo.refresh(
        Podcast(
          title: 'Dart Weekly',
          feedUrl: dartPodcast.feedUrl,
          id: 7,
          itunesId: 42,
        ),
      );
      await repo.refresh(dartPodcast, force: true);
      final feed = (await repo.read(dartPodcast.feedUrl))!;
      expect(feed.podcast.id, 7);
      expect(feed.podcast.itunesId, 42);
    });
  });

  test('new episodes: those that arrived since the page was last open, '
      'not started', () async {
    final repo = repository();
    Future<int?> fresh() async =>
        (await repo.watchCounts().first)[dartPodcast.feedUrl]?.fresh;
    final macros = Episode(
      guid: 'new',
      title: 'Macros',
      audioUrl: Uri.parse('https://example.com/new.mp3'),
      publishedAt: DateTime.utc(2026, 11, 27),
    );
    // First read (subscribing): nothing is new.
    await repo.refresh(dartPodcast);
    expect(await fresh(), 0);

    now = now.add(const Duration(days: 1));
    network
      ..etag = null
      ..feed = PodcastFeed(
        podcast: dartPodcast,
        episodes: [macros, nullSafetyEpisode, olderEpisode],
      );
    await repo.refresh(dartPodcast, force: true);
    expect(await fresh(), 1);

    // Its page opened: seen.
    now = now.add(const Duration(minutes: 1));
    await repo.markSeen(dartPodcast.feedUrl);
    expect(await fresh(), 0);
  });

  test('latest episodes: the subscriptions\' episodes, newest first', () async {
    final repo = repository();
    final store = SubscriptionStore(db);
    await store.subscribe(dartPodcast);
    final browsed = Podcast(
      title: 'Browsed',
      feedUrl: Uri.parse('https://example.com/other.xml'),
    );
    await repo.refresh(dartPodcast);
    await repo.refresh(browsed);

    final latest = await repo.watchLatest().first;
    expect(latest.map((i) => i.podcast.feedUrl).toSet(), {dartPodcast.feedUrl});
    final dates = [for (final i in latest) i.episode.publishedAt!];
    expect(dates, [...dates]..sort((a, b) => b.compareTo(a)));
  });

  test('browsed and unsubscribed feeds are forgotten at start', () async {
    final repo = repository();
    final store = SubscriptionStore(db);
    await store.subscribe(dartPodcast);
    final browsed = Podcast(
      title: 'Browsed',
      feedUrl: Uri.parse('https://example.com/other.xml'),
    );
    await repo.refresh(dartPodcast);
    await repo.refresh(browsed);
    expect(await repo.storedFeeds(), hasLength(2));

    await SubscriptionStore(db).load();
    expect(await repo.storedFeeds(), [dartPodcast.feedUrl]);
    expect(await rows(), hasLength(2));

    // Unsubscribed: kept until the next start, then forgotten.
    await store.unsubscribe(dartPodcast.feedUrl);
    expect(await repo.storedFeeds(), [dartPodcast.feedUrl]);
    await SubscriptionStore(db).load();
    expect(await repo.storedFeeds(), isEmpty);
    expect(await rows(), isEmpty);
  });
}

/// Holds every download until [gate] opens, counting them.
class _GatedFetcher implements FeedFetcher {
  _GatedFetcher(
    this._inner,
    this._gate, {
    required this.onStart,
    required this.onEnd,
  });

  final FeedFetcher _inner;
  final Future<void> _gate;
  final void Function() onStart;
  final void Function() onEnd;
  var started = 0;

  @override
  Future<FeedFetch> fetchFeed(
    Uri feedUrl, {
    String? etag,
    String? lastModified,
  }) async {
    started++;
    onStart();
    await _gate;
    onEnd();
    return _inner.fetchFeed(feedUrl, etag: etag, lastModified: lastModified);
  }
}

class _ThrowingFetcher implements FeedFetcher {
  _ThrowingFetcher(this.error);

  final Exception error;

  @override
  Future<FeedFetch> fetchFeed(
    Uri feedUrl, {
    String? etag,
    String? lastModified,
  }) => throw error;
}

extension on Episode {
  Episode withTitle(String title) => Episode(
    guid: guid,
    title: title,
    audioUrl: audioUrl,
    publishedAt: publishedAt,
    duration: duration,
  );
}
