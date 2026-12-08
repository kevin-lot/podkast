import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/motion.dart';
import 'package:podkast/src/ui/player/action_icons.dart';
import 'package:podkast/src/ui/player/player_actions.dart';

void main() {
  Widget host(Widget icon, {bool reduceMotion = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Center(child: icon),
    ),
  );

  testWidgets('a disabled action is dimmed and does not sink', (tester) async {
    await tester.pumpWidget(
      host(
        const LabelledIcon(
          enabled: false,
          icon: Icon(Icons.cast),
          label: 'Cast',
        ),
      ),
    );
    expect(find.byType(Squish), findsNothing);
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.38);

    await tester.pumpWidget(
      host(const LabelledIcon(icon: Icon(Icons.cast), label: 'Cast')),
    );
    expect(find.byType(Squish), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
  });

  testWidgets('the ink of an action clips its animations and its squish', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const LabelledIcon(icon: SpeedIcon(speed: 1.2), label: '1.2×')),
    );
    final clip = find.descendant(
      matching: find.byType(ClipRRect),
      of: find.byType(LabelledIcon),
    );
    expect(tester.widget<ClipRRect>(clip).borderRadius, LabelledIcon.inkRadius);
    expect(
      find.descendant(matching: find.byType(Squish), of: clip),
      findsOneWidget,
    );
    // The wind stops at the edge of the ink: nothing drawn is cut there.
    expect(
      tester.getRect(find.byKey(const ValueKey('speed-wind'))).width,
      24 + 2 * actionIconMargin,
    );
    expect(
      tester.getSize(find.byType(LabelledIcon)).width,
      greaterThanOrEqualTo(24 + 2 * actionIconMargin),
    );
  });

  testWidgets('the boost: still when off, waves while on', (tester) async {
    await tester.pumpWidget(host(const BoostIcon(level: 0)));
    expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(host(const BoostIcon(level: 2)));
    expect(find.byKey(const ValueKey('boost-waves')), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('Cast: the waves move while it connects', (tester) async {
    await tester.pumpWidget(host(const CastConnectingIcon()));
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('Up next: moves only while episodes wait', (tester) async {
    await tester.pumpWidget(host(const QueueIcon(running: false)));
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(host(const QueueIcon(running: true)));
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('the speed: still at 1×, wind without end otherwise', (
    tester,
  ) async {
    await tester.pumpWidget(host(const SpeedIcon(speed: 1)));
    expect(find.byKey(const ValueKey('speed-wind')), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(host(const SpeedIcon(speed: 1.2)));
    expect(find.byKey(const ValueKey('speed-wind')), findsOneWidget);
    // Still blowing long after the change.
    await tester.pump(const Duration(seconds: 10));
    expect(tester.hasRunningAnimations, isTrue);

    // Slower than 1× blows too.
    await tester.pumpWidget(host(const SpeedIcon(speed: 0.8)));
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('the sleep timer: "z" only while it runs', (tester) async {
    await tester.pumpWidget(
      host(const SleepZs(running: false, child: Icon(Icons.bedtime_outlined))),
    );
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(
      host(const SleepZs(running: true, child: Icon(Icons.bedtime))),
    );
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('without animations, all are still', (tester) async {
    await tester.pumpWidget(
      host(
        const Row(
          children: [
            BoostIcon(level: 3),
            CastConnectingIcon(),
            QueueIcon(running: true),
            SleepZs(running: true, child: Icon(Icons.bedtime)),
            SpeedIcon(speed: 1.3),
          ],
        ),
        reduceMotion: true,
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
  });
}
