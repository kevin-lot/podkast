import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/spinning_refresh.dart';

void main() {
  const mark = ColoredBox(key: ValueKey('mark'), color: Colors.teal);

  Future<Completer<void>> pumpList(WidgetTester tester) async {
    final refreshing = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpinningRefresh(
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
              of: find.byKey(const ValueKey('mark')),
              matching: find.byType(Transform),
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
}
