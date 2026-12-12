import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meteok/src/rain/meteo_france_client.dart';
import 'package:meteok/src/ui/day_view.dart';
import 'package:meteok/src/ui/rain_parts.dart';
import 'package:meteok/src/ui/rain_words.dart';

import '../forecasts.dart';

void main() {
  final day = DateTime(2026, 12, 11);

  /// The view of [day], seen the day before, with the rain of its hours.
  Widget view(List<num?> rain) {
    final forecast = parseHours(hoursJson(rain, start: day));
    return MaterialApp(
      home: Scaffold(
        body: DayView(
          day: forecast.day(day),
          name: DayName.tomorrow,
          now: DateTime(2026, 12, 10, 12),
          place: forecast.place,
          updated: forecast.updated,
        ),
      ),
    );
  }

  testWidgets('each hour is under its bar', (tester) async {
    await tester.pumpWidget(view(List.filled(24, 0)));
    for (final hour in [6, 12, 18]) {
      final label = find.text('${hour < 10 ? '0' : ''}$hour:00');
      // The left of the bar that starts at this hour.
      final bar = tester.getTopLeft(find.byType(RainBar).at(hour));
      expect(tester.getCenter(label).dx, moreOrLessEquals(bar.dx, epsilon: 1));
    }
  });

  testWidgets('hours with no value: a gap, and not a dry day', (tester) async {
    await tester.pumpWidget(view(List.filled(24, 0)));
    expect(find.text('No rain tomorrow'), findsOneWidget);
    final bar = tester.getTopLeft(find.byType(RainBar).at(20));
    await tester.pumpWidget(
      view([...List.filled(14, 0), null, null, ...List.filled(8, 0)]),
    );
    expect(find.text('Some hours are missing'), findsOneWidget);
    expect(find.byType(RainBar), findsNWidgets(22));
    // The bar of 20:00 keeps its place.
    final moved = tester.getTopLeft(find.byType(RainBar).at(18));
    expect(moved.dx, moreOrLessEquals(bar.dx, epsilon: 0.1));
  });

  testWidgets('rain and hours with no value: the rain', (tester) async {
    await tester.pumpWidget(view([1, null, ...List.filled(22, 0)]));
    expect(find.text('Rain tomorrow'), findsOneWidget);
    expect(find.text('00:00 to 01:00, light rain'), findsOneWidget);
  });
}
