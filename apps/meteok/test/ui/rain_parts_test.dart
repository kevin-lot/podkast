import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meteok/src/rain/rain_forecast.dart';
import 'package:meteok/src/ui/rain_icons.dart';
import 'package:meteok/src/ui/rain_parts.dart';

void main() {
  testWidgets('stronger rain: a higher bar, in a slot of one height', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RainGraph(
            bars: [
              for (final level in RainLevel.values)
                Expanded(child: RainBar(level: level, past: false)),
            ],
            times: const [],
            words: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final heights = <double>[];
    for (var i = 0; i < RainLevel.values.length; i++) {
      final slot = find.byType(RainBar).at(i);
      expect(tester.getSize(slot).height, RainGraph.barHeight);
      final boxes = find.descendant(
        matching: find.byType(DecoratedBox),
        of: slot,
      );
      // The slot, then its rain: at the bottom.
      expect(
        tester.getBottomLeft(boxes.last),
        tester.getBottomLeft(boxes.first),
      );
      heights.add(tester.getSize(boxes.last).height);
    }
    expect(heights.first, 0);
    expect(heights.last, RainGraph.barHeight);
    for (var i = 1; i < heights.length; i++) {
      expect(heights[i], greaterThan(heights[i - 1]));
    }
  });

  test('stronger rain is darker, in the light and the dark theme', () {
    for (final brightness in Brightness.values) {
      final colors = ColorScheme.fromSeed(
        brightness: brightness,
        seedColor: const Color(0xFF2A4C7C),
      );
      final light = [
        for (final level in RainLevel.values)
          if (level.isWet) levelColor(level, colors).computeLuminance(),
      ];
      expect(light, hasLength(3));
      expect(light[0], greaterThan(light[1]));
      expect(light[1], greaterThan(light[2]));
    }
  });
}
