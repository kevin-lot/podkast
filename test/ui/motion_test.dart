import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/motion.dart';

void main() {
  /// The icon's rotation (sine of its angle): negative is counter-clockwise.
  double angleOf(WidgetTester tester) => tester
      .widgetList<Transform>(
        find.descendant(
          of: find.byType(NudgeIconButton),
          matching: find.byType(Transform),
        ),
      )
      .map((t) => t.transform.entry(1, 0))
      .fold(0.0, (a, b) => b.abs() > a.abs() ? b : a);

  Widget nudge(VoidCallback onPressed, {bool reduceMotion = false}) =>
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Center(
            child: NudgeIconButton(
              icon: Icons.replay_10,
              tooltip: 'Back',
              direction: AxisDirection.left,
              onPressed: onPressed,
            ),
          ),
        ),
      );

  testWidgets('the ±10 s icon turns back and returns, and acts at once', (
    tester,
  ) async {
    var pressed = 0;
    await tester.pumpWidget(nudge(() => pressed++));
    expect(angleOf(tester), 0);

    await tester.tap(find.byTooltip('Back'));
    expect(pressed, 1);
    await tester.pump(); // Starts the animation clock.
    await tester.pump(const Duration(milliseconds: 120));
    // Counter-clockwise for "back".
    expect(angleOf(tester), lessThan(0));

    await tester.pumpAndSettle();
    expect(angleOf(tester), closeTo(0, 1e-9));
  });

  testWidgets('no nudge with animations turned off', (tester) async {
    await tester.pumpWidget(nudge(() {}, reduceMotion: true));
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(angleOf(tester), closeTo(0, 1e-9));
  });

  testWidgets('play and pause swap with a short transition', (tester) async {
    Widget icon(IconData data) =>
        MaterialApp(home: Center(child: SwapIcon(data)));
    await tester.pumpWidget(icon(Icons.play_arrow));
    await tester.pumpWidget(icon(Icons.pause));
    await tester.pump(const Duration(milliseconds: 50));
    // Both during the swap, the new one only afterwards.
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsNothing);
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });
}
