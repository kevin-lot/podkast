/// Finding podcasts: trending, search, opening one.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('browses trending, searches, and opens a podcast', (
    tester,
  ) async {
    final directory = FakeDirectory();
    await pumpApp(tester, directory: directory);
    await openFindPodcasts(tester);

    expect(find.text('Trending'), findsOneWidget);
    expect(find.text('Trending Show'), findsOneWidget);
    // Nothing is playing yet, so there is no mini player.
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.enterText(find.byType(SearchBar), 'nothing');
    await waitForSearch(tester);
    expect(find.text('No podcasts found for “nothing”.'), findsOneWidget);

    await openDartWeekly(tester);
    expect(directory.searches, ['nothing', 'dart']);
    expect(find.text('Null safety deep dive'), findsOneWidget);
    expect(find.text('20 Nov 2026 · 42 min'), findsOneWidget);
  });

  testWidgets('Find podcasts shows the stored Trending at once, offline too', (
    tester,
  ) async {
    final directory = FakeDirectory();
    await pumpApp(tester, directory: directory);
    await openFindPodcasts(tester);
    expect(find.text('Trending Show'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    directory.offline = true;
    await openFindPodcasts(tester);
    expect(find.text('Trending Show'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off), findsNothing);
    // Read less than an hour ago: not asked again.
    expect(directory.trendingCalls, 1);
  });

  group('search', () {
    testWidgets('fast typing sends a single request', (tester) async {
      final directory = FakeDirectory();
      await pumpApp(tester, directory: directory);
      await openFindPodcasts(tester);

      for (final text in ['d', 'da', 'dar', 'dart']) {
        await tester.enterText(find.byType(SearchBar), text);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(directory.searches, isEmpty); // Still typing.
      await waitForSearch(tester);
      expect(directory.searches, ['dart']);
    });

    testWidgets('fewer than 3 letters keeps trending, no request', (
      tester,
    ) async {
      final directory = FakeDirectory();
      await pumpApp(tester, directory: directory);
      await openFindPodcasts(tester);

      await tester.enterText(find.byType(SearchBar), 'da');
      await waitForSearch(tester);
      expect(directory.searches, isEmpty);
      expect(find.text('Trending'), findsOneWidget);
    });
  });
}
