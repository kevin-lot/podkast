import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/feed_refresher.dart';
import 'package:podkast/src/library/feed_repository.dart';
import 'package:podkast/src/library/subscriptions.dart';

import '../support/fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('refreshes subscriptions at start, and on return after 6 h', (
    tester,
  ) async {
    final db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    var now = DateTime.utc(2026, 11, 26, 9);
    final network = FakeFeedFetcher();
    final subscriptions = SubscriptionStore(db);
    await subscriptions.subscribe(dartPodcast);
    final refresher = FeedRefresher(
      feeds: FeedRepository(db: db, fetcher: network, clock: () => now),
      subscriptions: subscriptions,
    );
    addTearDown(refresher.dispose);

    Future<void> backToTheApp() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      // The run it started (database work completes as frames pass).
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
    }

    refresher.start();
    await refresher.refreshNow();
    expect(network.requests, hasLength(1));

    now = now.add(const Duration(hours: 5));
    await backToTheApp();
    expect(network.requests, hasLength(1));

    now = now.add(const Duration(hours: 2));
    await backToTheApp();
    expect(network.requests, hasLength(2));
  });
}
