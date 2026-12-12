import 'package:flutter_test/flutter_test.dart';
import 'package:meteok/src/rain/hourly_forecast.dart';
import 'package:meteok/src/rain/meteo_france_client.dart';
import 'package:meteok/src/rain/rain_forecast.dart';

import '../forecasts.dart';

void main() {
  final today = DateTime(2026, 12, 10);
  final tomorrow = DateTime(2026, 12, 11);

  test('the levels follow the rain of one hour', () {
    expect([0, 0.1, 2.5, 2.6, 7.6, 7.7].map((mm) => rainLevelOf(mm * 1.0)), [
      RainLevel.dry,
      RainLevel.light,
      RainLevel.light,
      RainLevel.moderate,
      RainLevel.moderate,
      RainLevel.heavy,
    ]);
  });

  test('a day goes from midnight to midnight', () {
    // From 14:00 today: 10 hours today, then 24 tomorrow, then 2 more.
    final forecast = parseHours(
      hoursJson(
        [...List.filled(10, 0), ...List.filled(24, 1), 0, 0],
        days: {'2026-12-11': (3.4, 9.6)},
        start: DateTime(2026, 12, 10, 14),
      ),
    );
    final first = forecast.day(DateTime(2026, 12, 10, 15, 30));
    expect(first.steps, hasLength(10));
    expect(first.steps.every((step) => !step.level.isWet), isTrue);
    expect(first.range, isNull);
    final second = forecast.day(tomorrow);
    expect(second.start, tomorrow);
    expect(second.end, DateTime(2026, 12, 12));
    expect(second.steps, hasLength(24));
    expect(second.steps.every((step) => step.level.isWet), isTrue);
    expect(second.range, (highest: 9.6, lowest: 3.4));
  });

  test('a step on midnight: each day has its part', () {
    final forecast = parseHours(
      hoursJson([3], hours: 'rain_3h', start: DateTime(2026, 12, 11, 0, 30)),
    );
    final before = forecast.day(today).steps.single;
    final after = forecast.day(tomorrow).steps.single;
    expect(before.end, tomorrow);
    expect(before.length, const Duration(minutes: 90));
    expect(after.start, tomorrow);
    expect(after.length, const Duration(minutes: 90));
    // 3 mm in 3 hours is 1 mm in one hour.
    expect(after.level, RainLevel.light);
  });

  test('the rain to come: the hours that touch are one rain', () {
    final day = parseHours(
      hoursJson([1, 0, 1, 3, 1, 0, 8], start: DateTime(2026, 12, 10, 10)),
    ).day(today);
    final rain = day.steps.rainAfter(DateTime(2026, 12, 10, 11));
    // The rain of 10:00 is over.
    expect(rain.map((r) => (r.start.toLocal().hour, r.end.toLocal().hour)), [
      (12, 15),
      (16, 17),
    ]);
    expect(rain.map((r) => r.level), [RainLevel.moderate, RainLevel.heavy]);
  });

  test('a rain in progress keeps its start, not its past level', () {
    final day = parseHours(
      hoursJson([8, 1, 1, 0], start: DateTime(2026, 12, 10, 10)),
    ).day(today);
    final rain = day.steps.rainAfter(DateTime(2026, 12, 10, 11, 10)).single;
    expect((rain.start.toLocal().hour, rain.end.toLocal().hour), (10, 13));
    expect(rain.level, RainLevel.light);
  });

  test('an hour with no rain value: the day is not complete', () {
    final start = DateTime(2026, 12, 11);
    DayForecast day(List<num?> rain) =>
        parseHours(hoursJson(rain, start: start)).day(tomorrow);
    expect(day(List.filled(24, 0)).completeAfter(today), isTrue);
    final gap = day([...List.filled(14, 0), null, ...List.filled(9, 0)]);
    expect(gap.completeAfter(today), isFalse);
    // The hours that passed do not count.
    expect(gap.completeAfter(DateTime(2026, 12, 11, 15)), isTrue);
    expect(day(List.filled(20, 0)).completeAfter(today), isFalse);
  });

  test('outside France, only sums of 6 hours: no forecast here', () {
    expect(
      () => parseHours(hoursJson([1, 2], hours: 'rain_6h', start: today)),
      throwsA(isA<NoRainForecastHere>()),
    );
  });

  test('an unknown format is an error, not a dry day', () {
    expect(() => parseHours({'type': 'Feature'}), throwsFormatException);
    expect(
      () => parseHours(hoursJson([], start: today)),
      throwsFormatException,
    );
  });
}
