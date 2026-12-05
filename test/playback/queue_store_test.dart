import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/subscriptions.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/playback/playback.dart';
import 'package:podkast/src/playback/queue_store.dart';
import 'package:podkast/src/playback/sleep_timer.dart';

NowPlaying _item(String id) => NowPlaying(
  episode: Episode(
    audioUrl: Uri.parse('https://example.com/$id.mp3'),
    duration: const Duration(minutes: 42),
    guid: id,
    publishedAt: DateTime.utc(2026, 11, 20),
    title: 'Episode $id',
  ),
  podcast: Podcast(
    artworkUrl: Uri.parse('https://example.com/art.jpg'),
    feedUrl: Uri.parse('https://example.com/feed.xml'),
    title: 'Show',
  ),
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('DatabaseQueueStore keeps the order and episode details', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DatabaseQueueStore(db);

    await store.save([_item('b'), _item('a'), _item('c')]);
    await store.save([_item('c'), _item('a')]); // Replaces, doesn't append.

    final loaded = await DatabaseQueueStore(db).load();
    expect(loaded.map((i) => i.episode.guid), ['c', 'a']);
    final first = loaded.first;
    expect(first.episode.duration, const Duration(minutes: 42));
    expect(first.episode.publishedAt, DateTime.utc(2026, 11, 20));
    expect(first.podcast.artworkUrl, Uri.parse('https://example.com/art.jpg'));
  });

  test('DatabaseQueueStore reads the episode rows: current details, kept '
      'when unsubscribed, left out once deleted', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DatabaseQueueStore(db);
    await store.save([_item('a'), _item('b')]);
    await store.saveCurrent(_item('c'));

    // The feed renamed an episode: the queue shows the new title.
    await (db.update(db.episodes)..where((e) => e.guid.equals('a'))).write(
      const EpisodesCompanion(title: Value('Renamed')),
    );
    // Not subscribed (as after unsubscribing): the startup cleanup keeps
    // what the queue and the player point at.
    await SubscriptionStore(db).load();
    var loaded = await DatabaseQueueStore(db).load();
    expect(loaded.map((i) => i.episode.title), ['Renamed', 'Episode b']);
    expect((await store.loadCurrent())?.episode.guid, 'c');

    // A row gone (a deleted local file): left out, the rest still loads.
    await (db.delete(db.episodes)..where((e) => e.guid.equals('a'))).go();
    loaded = await DatabaseQueueStore(db).load();
    expect(loaded.map((i) => i.episode.guid), ['b']);
  });

  group('SleepTimer', () {
    test('the part left: from 1 to 0, full while the length is unknown', () {
      final timer = SleepTimer()..start(const Duration(minutes: 10));
      expect(timer.value!.left, 1);
      timer.tick(const Duration(minutes: 5));
      expect(timer.value!.left, 0.5);
      expect(
        const SleepTimerState(
          endOfEpisode: true,
          remaining: Duration.zero,
        ).left,
        1,
      );
    });

    test('end of episode with an unknown length waits for the end', () {
      final timer = SleepTimer()..startEndOfEpisode(Duration.zero);
      expect(timer.tick(const Duration(minutes: 5)), isFalse);
      expect(timer.isEndOfEpisode, isTrue);
    });

    test('expires once, then is cleared', () {
      final timer = SleepTimer()..start(const Duration(seconds: 2));
      expect(timer.tick(const Duration(seconds: 1)), isFalse);
      expect(timer.tick(const Duration(seconds: 1)), isTrue);
      expect(timer.isActive, isFalse);
      expect(timer.tick(const Duration(seconds: 1)), isFalse);
    });
  });
}
