/// The texts of the players never overlap, on a phone and on a tablet.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/player/mini_player.dart';
import 'package:podkast/src/ui/player/player_screen.dart';
import 'package:podkast/src/ui/player/side_player.dart';
import 'package:podkast/src/ui/progress_outline.dart';

import '../support/app_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// The texts drawn under [of], with their place on the screen.
  List<(String, Rect)> textsIn(WidgetTester tester, Finder of) => [
    for (final element
        in find.descendant(matching: find.byType(RichText), of: of).evaluate())
      // Not an icon: Flutter draws one as a text.
      if (element.findAncestorWidgetOfExactType<Icon>() == null)
        if (element.renderObject case final RenderParagraph paragraph
            when paragraph.hasSize && paragraph.size.width > 0)
          (
            paragraph.text.toPlainText(),
            MatrixUtils.transformRect(
              paragraph.getTransformTo(null),
              Offset.zero & paragraph.size,
            ),
          ),
  ];

  /// The pairs of texts under [of] that overlap.
  List<String> overlaps(WidgetTester tester, Finder of) {
    final texts = textsIn(tester, of);
    return [
      for (var i = 0; i < texts.length; i++)
        for (var j = i + 1; j < texts.length; j++)
          if (texts[i].$2.overlaps(texts[j].$2))
            '"${texts[i].$1}" ${texts[i].$2} and "${texts[j].$1}" ${texts[j].$2}',
    ];
  }

  testWidgets('the full player: the same space above the artwork, under '
      'it and at the bottom', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await openDartWeekly(tester);
    await tester.tap(find.text('Null safety deep dive'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        matching: find.text('Dart Weekly'),
        of: find.byType(MiniPlayer),
      ),
    );
    await tester.pumpAndSettle();

    final player = find.byType(PlayerScreen);
    Rect rectOf(Finder finder) =>
        tester.getRect(find.descendant(matching: finder, of: player).first);
    // The outline is the edge of the artwork that the eye sees.
    final artwork = rectOf(find.byType(ProgressOutline));
    final title = rectOf(find.text('Null safety deep dive'));
    final lastRow = rectOf(find.byTooltip('Playback speed'));

    final aboveArtwork = artwork.top - tester.getRect(player).top;
    final underArtwork = title.top - artwork.bottom;
    final underControls = 915 - lastRow.bottom;
    expect(underArtwork, greaterThanOrEqualTo(24));
    expect(aboveArtwork, moreOrLessEquals(underArtwork));
    expect(underArtwork, moreOrLessEquals(underControls));
  });

  for (final size in const [
    Size(412, 915), // A phone.
    Size(915, 412), // The phone on its side.
    Size(800, 600),
    Size(1280, 800), // A tablet on its side.
  ]) {
    testWidgets('no texts overlap in the players at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await openDartWeekly(tester);
      await tester.tap(find.text('Null safety deep dive'));
      await tester.pumpAndSettle();

      final dock = find.byType(SidePlayer).evaluate().isEmpty
          ? find.byType(MiniPlayer)
          : find.byType(SidePlayer);
      expect(overlaps(tester, dock), isEmpty);

      // The full player: a tap on the podcast's title in the dock.
      await tester.tap(
        find.descendant(matching: find.text('Dart Weekly'), of: dock),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(overlaps(tester, find.byType(PlayerScreen)), isEmpty);
    });
  }
}
