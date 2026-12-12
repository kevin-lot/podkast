/// The rain and the temperature of the next days at one place, hour by hour.
library;

import 'rain_forecast.dart';

/// The lowest and the highest temperature of a day, in °C.
typedef TemperatureRange = ({double highest, double lowest});

/// The level of [rain] mm in one hour: the limits of the American
/// Meteorological Society.
RainLevel rainLevelOf(double rain) => switch (rain) {
  <= 0 => RainLevel.dry,
  <= 2.5 => RainLevel.light,
  <= 7.6 => RainLevel.moderate,
  _ => RainLevel.heavy,
};

/// The forecast of one day, from [start] to [end]: midnight to midnight.
class DayForecast {
  const DayForecast({
    required this.end,
    required this.start,
    required this.steps,
    required this.temperatures,
    this.range,
  });

  final DateTime end;

  /// Null when Météo-France does not give it.
  final TemperatureRange? range;

  final DateTime start;

  /// The steps of the day, in the order of time. Today has no step for the
  /// hours that passed: Météo-France no longer gives them.
  final List<RainStep> steps;

  /// The temperature at a time, in °C.
  final Map<DateTime, double> temperatures;

  /// The rain still to come at [now]: one step for all the hours that touch,
  /// with their strongest level.
  List<RainStep> rainAfter(DateTime now) {
    final rain = <RainStep>[];
    for (final step in steps) {
      if (!step.level.isWet || !step.end.isAfter(now)) continue;
      final last = rain.lastOrNull;
      if (last == null || last.end.isBefore(step.start)) {
        rain.add(step);
        continue;
      }
      rain.last = RainStep(
        end: step.end,
        level: last.level.stronger(step.level),
        start: last.start,
      );
    }
    return rain;
  }
}

/// The forecast of Météo-France for the next days at [place].
class HourlyForecast {
  const HourlyForecast({
    required this.place,
    required this.ranges,
    required this.steps,
    required this.temperatures,
    required this.updated,
  });

  final String place;

  /// The temperatures of a day, by its local midnight.
  final Map<DateTime, TemperatureRange> ranges;

  /// One step for each hour, then for 3 hours after about 2 days.
  final List<RainStep> steps;

  /// The temperature at a time in UTC, in °C.
  final Map<DateTime, double> temperatures;

  final DateTime updated;

  /// The local day of [time].
  DayForecast day(DateTime time) {
    final local = time.toLocal();
    final start = DateTime(local.year, local.month, local.day);
    // Not 24 hours: a day has 23 or 25 hours when the clock changes.
    final end = DateTime(local.year, local.month, local.day + 1);
    return DayForecast(
      end: end,
      range: ranges[start],
      start: start,
      steps: [
        for (final step in steps)
          if (step.end.isAfter(start) && step.start.isBefore(end))
            RainStep(
              end: step.end.isAfter(end) ? end : step.end,
              level: step.level,
              start: step.start.isBefore(start) ? start : step.start,
            ),
      ],
      temperatures: temperatures,
    );
  }
}
