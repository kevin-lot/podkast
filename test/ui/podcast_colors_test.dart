import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/ui/artwork.dart';
import 'package:podkast/src/ui/podcast_colors.dart';

void main() {
  late ProviderContainer container;

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  Future<ColorScheme> colorsOf(WidgetTester tester, Uri? cover) async =>
      // Image decoding only progresses in real time.
      (await tester.runAsync(
        () => container.read(
          coverColorsProvider(cover, 'Dart Weekly', Brightness.light).future,
        ),
      ))!;

  ColorScheme fromTitle() => ColorScheme.fromSeed(
    seedColor: TitleArtwork.colorOf('Dart Weekly'),
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );

  testWidgets('from the cover, kept for the session', (tester) async {
    final cover = Uri.file(File('test/fixtures/cover.png').absolute.path);

    final scheme = await colorsOf(tester, cover);

    expect(scheme.brightness, Brightness.light);
    expect(scheme.primary, isNot(fromTitle().primary));
    expect(
      container
          .read(coverColorsProvider(cover, 'Dart Weekly', Brightness.light))
          .value,
      same(scheme),
    );
  });

  testWidgets('without a cover, or an unreadable one: the title tile colour', (
    tester,
  ) async {
    expect((await colorsOf(tester, null)).primary, fromTitle().primary);
    final broken = Uri.file(File('test/fixtures/nope.png').absolute.path);
    expect((await colorsOf(tester, broken)).primary, fromTitle().primary);
  });

  test('listening colours: started is the main colour, unplayed softer', () {
    final scheme = fromTitle();
    expect(scheme.started, scheme.primary);
    expect(scheme.unplayed, isNot(scheme.primary));
  });

  group('a change of podcast', () {
    Podcast show(String title) => Podcast(
      title: title,
      feedUrl: Uri.parse('https://example.com/$title.xml'),
    );
    Color primaryOf(String title) => ColorScheme.fromSeed(
      seedColor: TitleArtwork.colorOf(title),
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    ).primary;

    late Color shown;
    Future<void> pump(
      WidgetTester tester,
      String title, {
      bool reduceMotion = false,
    }) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduceMotion),
              child: PodcastColors(
                podcast: show(title),
                child: Builder(
                  builder: (context) {
                    shown = Theme.of(context).colorScheme.primary;
                    return const SizedBox();
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(); // The colours of the title, computed.
    }

    testWidgets('fades from one podcast\'s colours to the other', (
      tester,
    ) async {
      await pump(tester, 'Alpha');
      await tester.pumpAndSettle();
      expect(shown, primaryOf('Alpha'));

      await pump(tester, 'Omega');
      await tester.pump(PodcastColors.fade ~/ 2);
      expect(shown, isNot(primaryOf('Alpha')));
      expect(shown, isNot(primaryOf('Omega')));

      await tester.pumpAndSettle();
      expect(shown, primaryOf('Omega'));
    });

    testWidgets('without animations, the colours change at once', (
      tester,
    ) async {
      await pump(tester, 'Alpha', reduceMotion: true);
      await pump(tester, 'Omega', reduceMotion: true);
      await tester.pump();
      expect(shown, primaryOf('Omega'));
    });
  });
}
