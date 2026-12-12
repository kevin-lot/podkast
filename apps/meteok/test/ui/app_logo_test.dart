import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meteok/src/ui/app_logo.dart';

void main() {
  Future<void> pumpTurning(
    WidgetTester tester, {
    required bool turning,
    bool reduceMotion = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Turning(
        turning: turning,
        child: const SizedBox.square(dimension: 10),
      ),
    ),
  );

  double turns(WidgetTester tester) => tester
      .widget<RotationTransition>(find.byType(RotationTransition))
      .turns
      .value;

  test('the launcher icon has the colours and the K of the logo', () {
    Set<String> found(String path, String pattern) =>
        RegExp(pattern)
            .allMatches(File(path).readAsStringSync())
            .map((m) => m[1]!)
            .toSet();

    const logo = 'assets/icon/meteok.svg';
    const background =
        'android/app/src/main/res/drawable/ic_launcher_background.xml';
    for (final (svg, xml) in [
      ('offset="0" stop-color', 'startColor'),
      ('offset="1" stop-color', 'endColor'),
    ]) {
      final color = found(logo, '$svg="(#[0-9A-F]{6})"');
      expect(color, hasLength(1));
      expect(found(background, '$xml="(#[0-9A-F]{6})"'), color);
    }
    const uses = '<use (.*)/>';
    expect(found(logo, uses), isNotEmpty);
    expect(found('assets/icon/meteok_foreground.svg', uses), found(logo, uses));
  });

  test('the disc colour is the middle of the icon gradient', () {
    final svg = File('assets/icon/meteok.svg').readAsStringSync();
    final stops = RegExp('stop-color="#([0-9A-Fa-f]{6})"')
        .allMatches(svg)
        .map((m) => Color(0xFF000000 | int.parse(m[1]!, radix: 16)))
        .toList();
    expect(stops, hasLength(2));

    final middle = Color.lerp(stops.first, stops.last, 0.5)!;
    // Near enough that no ring shows around the icon.
    for (final (got, want) in [
      (AppLogo.color.r, middle.r),
      (AppLogo.color.g, middle.g),
      (AppLogo.color.b, middle.b),
    ]) {
      expect(got, moreOrLessEquals(want, epsilon: 16 / 255));
    }
  });

  testWidgets('it turns, then ends its turn when it stops', (tester) async {
    await pumpTurning(tester, turning: true);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(turns(tester), moreOrLessEquals(0.3, epsilon: 0.01));
    await pumpTurning(tester, turning: false);
    await tester.pumpAndSettle();
    expect(turns(tester), 1);
    // It starts again from the top.
    await pumpTurning(tester, turning: true);
    await tester.pump(const Duration(milliseconds: 250));
    expect(turns(tester), moreOrLessEquals(0.25, epsilon: 0.01));
  });

  testWidgets('without animations, it does not turn', (tester) async {
    await pumpTurning(tester, reduceMotion: true, turning: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(turns(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('not turning: it stays still', (tester) async {
    await pumpTurning(tester, turning: false);
    await tester.pump(const Duration(seconds: 1));
    expect(turns(tester), 0);
  });
}
