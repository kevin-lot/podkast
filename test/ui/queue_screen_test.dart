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
}
