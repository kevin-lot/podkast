import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/playback/playback.dart';
import 'package:podkast/src/providers/services.dart';
import 'package:podkast/src/ui/player/queue_screen.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('each queued episode in its own podcast colours', (tester) async {
    NowPlaying item(String show, String title) {
      final podcast = Podcast(
        title: show,
        feedUrl: Uri.parse('https://example.com/$show.xml'),
      );
      return NowPlaying(
        podcast: podcast,
        episode: Episode(
          guid: title,
          title: title,
          audioUrl: Uri.parse('https://example.com/$title.mp3'),
        ),
      );
    }

    final playback = FakePlayback()
      ..nowPlaying.value = item('Alpha', 'Playing')
      ..upNext.value = [
        item('Alpha', 'A1'),
        item('Zebra Talk', 'Z1'),
        item('Alpha', 'A2'),
      ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playbackProvider.overrideWithValue(playback)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context).push(QueueScreen.route(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    Color stripOf(String title) {
      final strip = tester.widget<DecoratedBox>(
        find.ancestor(
          of: find.text(title),
          matching: find.byKey(const ValueKey('podcast-strip')),
        ),
      );
      return ((strip.decoration as BoxDecoration).border! as Border).left.color;
    }

    expect(stripOf('A1'), stripOf('A2'));
    expect(stripOf('A1'), isNot(stripOf('Z1')));
    // "Now playing" and the bar: the playing podcast's colours.
    expect(stripOf('Playing'), stripOf('A1'));
  });

  testWidgets('no title bar: "Clear" on the line of "Up next"', (tester) async {
    NowPlaying item(String title) => NowPlaying(
      podcast: Podcast(
        title: 'Alpha',
        feedUrl: Uri.parse('https://example.com/alpha.xml'),
      ),
      episode: Episode(
        guid: title,
        title: title,
        audioUrl: Uri.parse('https://example.com/$title.mp3'),
      ),
    );
    final playback = FakePlayback()
      ..nowPlaying.value = item('Playing')
      ..upNext.value = [item('A1')];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playbackProvider.overrideWithValue(playback)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context).push(QueueScreen.route(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(QueueScreen),
        matching: find.byType(AppBar),
      ),
      findsNothing,
    );
    final heading = tester.getRect(find.text('Up next'));
    final clear = tester.getRect(find.text('Clear'));
    expect(clear.center.dy, moreOrLessEquals(heading.center.dy, epsilon: 1));
    expect(clear.left, greaterThan(heading.right));
  });

  group('rows that fold and unfold', () {
    NowPlaying item(String title) => NowPlaying(
      podcast: Podcast(
        title: 'Alpha',
        feedUrl: Uri.parse('https://example.com/alpha.xml'),
      ),
      episode: Episode(
        guid: title,
        title: title,
        audioUrl: Uri.parse('https://example.com/$title.mp3'),
      ),
    );

    Future<FakePlayback> open(
      WidgetTester tester, {
      bool reduceMotion = false,
    }) async {
      final playback = FakePlayback()
        ..nowPlaying.value = item('Playing')
        ..upNext.value = [item('A1'), item('A2')];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [playbackProvider.overrideWithValue(playback)],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: reduceMotion),
              child: child!,
            ),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    Navigator.of(context).push(QueueScreen.route(context)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return playback;
    }

    /// How far the row of [title] is unfolded, 0 to 1.
    double unfoldedOf(WidgetTester tester, String title) => tester
        .widget<SizeTransition>(
          find
              .ancestor(
                of: find.text(title),
                matching: find.byType(SizeTransition),
              )
              .first,
        )
        .sizeFactor
        .value;

    testWidgets('the first rows are there; an added one unfolds', (
      tester,
    ) async {
      final playback = await open(tester);
      expect(unfoldedOf(tester, 'A1'), 1);

      playback.upNext.value = [...playback.upNext.value, item('New')];
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(unfoldedOf(tester, 'New'), inExclusiveRange(0, 1));

      await tester.pumpAndSettle();
      expect(unfoldedOf(tester, 'New'), 1);
    });

    testWidgets('a removed row folds away, then leaves the queue', (
      tester,
    ) async {
      final playback = await open(tester);
      await tester.tap(find.byTooltip('Remove from queue').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(unfoldedOf(tester, 'A1'), inExclusiveRange(0, 1));
      expect(playback.calls, isNot(contains('removeFromQueue 0')));

      await tester.pumpAndSettle();
      expect(playback.calls, contains('removeFromQueue 0'));
      expect(find.text('A1'), findsNothing);
    });

    testWidgets('without animations, a removed row leaves at once', (
      tester,
    ) async {
      final playback = await open(tester, reduceMotion: true);
      await tester.tap(find.byTooltip('Remove from queue').first);
      await tester.pump();
      await tester.pump();
      expect(playback.calls, contains('removeFromQueue 0'));
    });
  });
}
