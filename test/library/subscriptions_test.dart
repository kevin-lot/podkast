import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/subscriptions.dart';
import 'package:podkast/src/models/podcast.dart';

final _now = DateTime.utc(2026, 11, 25, 9);
final _show = Podcast(
  title: 'Show',
  author: 'Jane',
  feedUrl: Uri.parse('https://example.com/feed.xml'),
  artworkUrl: Uri.parse('https://example.com/art.jpg'),
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  group('SubscriptionStore', () {
    test('subscribes, persists and unsubscribes', () async {
      final store = SubscriptionStore(db, clock: () => _now);
      await store.load();
      expect(store.podcasts, isEmpty);

      await store.subscribe(_show);
      expect(store.isSubscribed(_show.feedUrl), isTrue);

      final reloaded = SubscriptionStore(db);
      await reloaded.load();
      expect(reloaded.podcasts.single.title, 'Show');
      expect(reloaded.podcasts.single.author, 'Jane');
      expect(reloaded.podcasts.single.artworkUrl, _show.artworkUrl);

      await reloaded.unsubscribe(_show.feedUrl);
      expect(reloaded.isSubscribed(_show.feedUrl), isFalse);
      final again = SubscriptionStore(db);
      await again.load();
      expect(again.podcasts, isEmpty);
    });

    test('sorts by title, ignoring case', () async {
      final store = SubscriptionStore(db);
      for (final title in ['zebra', 'Alpha', 'mango']) {
        await store.subscribe(
          Podcast(title: title, feedUrl: Uri.parse('https://x.test/$title')),
        );
      }
      expect(store.podcasts.map((p) => p.title), ['Alpha', 'mango', 'zebra']);
    });
  });
}
