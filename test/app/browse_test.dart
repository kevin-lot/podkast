/// Finding podcasts: trending, search, opening one.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/data/rss_feed.dart' show FeedException;
import 'package:podkast/src/models/podcast.dart';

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

  testWidgets('a failed address tells why', (tester) async {
    final directory = FakeDirectory(
      error: const FeedException('Could not load this address (404).'),
    );
    await pumpApp(tester, directory: directory);
    await openFindPodcasts(tester);
    expect(
      find.text('Search podcasts, or paste a feed address'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(SearchBar), 'https://a.fr/rss');
    await waitForSearch(tester);

    expect(find.text('Could not load this address (404).'), findsOneWidget);
  });

  testWidgets('search results tell copies apart: episodes, last episode, '
      'host, and the directories that found them', (tester) async {
    final last = DateTime.utc(2026, 11, 25, 12);
    final directory = FakeDirectory(
      results: [
        Podcast(
          author: 'France Inter',
          episodeCount: 147,
          feedUrl: Uri.parse('https://www.radiofrance-podcast.net/a.xml'),
          foundBy: const {DirectorySource.apple, DirectorySource.podcastIndex},
          lastEpisodeAt: last,
          title: 'Affaires sensibles',
        ),
        Podcast(
          episodeCount: 750,
          feedUrl: Uri.parse('https://www.spreaker.com/show/1/episodes/feed'),
          foundBy: const {DirectorySource.podcastIndex},
          lastEpisodeAt: last,
          title: 'Affaires sensibles',
        ),
      ],
    );
    await pumpApp(tester, directory: directory);
    await openFindPodcasts(tester);
    await tester.enterText(find.byType(SearchBar), 'affaires');
    await waitForSearch(tester);

    expect(
      find.text('147 episodes · 25 Nov 2026 · radiofrance-podcast.net'),
      findsOneWidget,
    );
    expect(
      find.text('750 episodes · 25 Nov 2026 · spreaker.com'),
      findsOneWidget,
    );
    expect(find.text('Apple'), findsOneWidget);
    expect(find.text('Podcast Index'), findsNWidgets(2));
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
