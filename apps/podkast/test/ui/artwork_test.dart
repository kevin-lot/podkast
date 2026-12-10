import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/artwork.dart';

void main() {
  final cover = Uri.file(File('test/fixtures/cover.png').absolute.path);

  /// [changed] flips an inherited value the image depends on, as the app
  /// coming back to the foreground does: it resolves the image again.
  Widget app({bool changed = false}) => MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(invertColors: changed),
        child: Center(child: Artwork(size: 100, url: cover)),
      ),
    ),
  );

  RawImage raw(WidgetTester tester) => tester.widget(find.byType(RawImage));

  /// File decoding only progresses in real time.
  Future<void> loadInRealTime(WidgetTester tester) async {
    for (var i = 0; i < 50 && raw(tester).image == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  testWidgets('fades in on first load only, not when reloaded after the '
      'image cache is emptied (app back from the background)', (tester) async {
    await tester.pumpWidget(app());
    // Loading: the placeholder under a transparent image.
    expect(find.byIcon(Icons.podcasts), findsOneWidget);
    await loadInRealTime(tester);
    expect(raw(tester).image, isNotNull);
    await tester.pumpAndSettle();

    // What Android's memory warning does when the app is hidden.
    imageCache.clear();
    imageCache.clearLiveImages();
    await tester.pumpWidget(app(changed: true));
    await tester.pump();

    // The old frame stays on screen meanwhile: no placeholder, no fade.
    expect(raw(tester).image, isNotNull);
    expect(find.byIcon(Icons.podcasts), findsNothing);
    expect(find.byType(AnimatedOpacity), findsNothing);
  });

  group('without a URL', () {
    Future<void> pump(WidgetTester tester, {String? fallbackTitle}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: Artwork(
                fallbackTitle: fallbackTitle,
                size: 100,
                url: null,
              ),
            ),
          ),
        );

    testWidgets('a podcast icon on a colour', (tester) async {
      await pump(tester);
      expect(find.byIcon(Icons.podcasts), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('the fallback title on its colour', (tester) async {
      await pump(tester, fallbackTitle: 'Dart Weekly');
      expect(find.byType(TitleArtwork), findsOneWidget);
      expect(find.text('Dart Weekly'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });
}
