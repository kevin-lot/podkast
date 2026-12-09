import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/spinning_refresh.dart';

void main() {
  const mark = ColoredBox(color: Colors.teal, key: ValueKey('mark'));

  Future<Completer<void>> pumpList(WidgetTester tester, {Color? color}) async {
    final refreshing = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpinningRefresh(
            color: color,
            mark: mark,
            onRefresh: () => refreshing.future,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < 30; i++)
                  SizedBox(height: 40, child: Text('Item $i')),
              ],
            ),
          ),
        ),
      ),
    );
    return refreshing;
  }

  double turnOf(WidgetTester tester) => tester
      .widget<Transform>(
        find
            .ancestor(
              matching: find.byType(Transform),
              of: find.byKey(const ValueKey('mark')),
            )
            .first,
      )
      .transform
      .getRotation()
      .entry(1, 0);

  testWidgets('the mark comes with the pull, spins, then goes', (tester) async {
    final refreshing = await pumpList(tester);
    expect(find.byKey(const ValueKey('mark')), findsNothing);

    await tester.fling(find.text('Item 0'), const Offset(0, 300), 1000);
    // Frame by frame: the indicator snaps back, then refreshes.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('mark')), findsOneWidget);

    // It spins while the refresh runs.
    final before = turnOf(tester);
    await tester.pump(const Duration(milliseconds: 250));
    expect(turnOf(tester), isNot(before));

    refreshing.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mark')), findsNothing);
  });

  /// No frame shows the mark. It must be built at least once, off stage:
  /// if not, the indicator started no pull, and nothing was tested.
  Future<void> expectNoMarkWhile(
    WidgetTester tester,
    Future<void> Function() scroll,
  ) async {
    final shown = find.byKey(const ValueKey('mark'));
    final built = find.byKey(const ValueKey('mark'), skipOffstage: false);
    var wasBuilt = false;
    Future<void> frame() async {
      expect(shown, findsNothing);
      wasBuilt |= built.evaluate().isNotEmpty;
    }

    await scroll();
    await frame();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await frame();
    }
    expect(wasBuilt, isTrue);
  }

  // From the top, the indicator starts a pull, then cancels it.
  testWidgets('a scroll down from the top shows no mark', (tester) async {
    await pumpList(tester);
    await expectNoMarkWhile(tester, () async {
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Item 5')),
      );
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(0, -30));
        await tester.pump();
        expect(find.byKey(const ValueKey('mark')), findsNothing);
      }
      await finger.up();
    });
  });

  // The cancel comes when the list stops, at its bottom.
  testWidgets('a fling down from the top shows no mark', (tester) async {
    await pumpList(tester);
    await expectNoMarkWhile(
      tester,
      () => tester.fling(find.text('Item 5'), const Offset(0, -2000), 3000),
    );
    expect(find.text('Item 29'), findsOneWidget);
  });

  testWidgets('the circle under the mark takes the given color', (
    tester,
  ) async {
    await pumpList(tester, color: Colors.purple);
    await tester.fling(find.text('Item 0'), const Offset(0, 300), 1000);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final circle = tester.widget<Material>(
      find
          .ancestor(
            matching: find.byType(Material),
            of: find.byKey(const ValueKey('mark')),
          )
          .first,
    );
    expect(circle.color, Colors.purple);
  });
}
