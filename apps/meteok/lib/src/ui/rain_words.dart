/// The words of the rain screen: the main sentence and the lines under it.
library;

import '../place.dart';
import '../rain/hourly_forecast.dart';
import '../rain/meteo_france_client.dart';
import '../rain/rain_forecast.dart';

/// Under the graph of a forecast that Météo-France flags at this place.
const flaggedNote =
    'Météo-France flags this place. The forecast may be less precise here.';

/// The local time of [time], as "14:05".
String clock(DateTime time) {
  final local = time.toLocal();
  return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

/// The sentence of a day that the user reads first.
String dayHeadline(DayForecast day, DayName name, DateTime now) {
  if (day.steps.isEmpty) return 'No forecast yet';
  final wet = day.steps.rainAfter(now).isNotEmpty;
  // An hour that is not known is not a dry hour.
  if (!wet && !day.completeAfter(now)) return 'Some hours are missing';
  return switch (name) {
    DayName.today => wet ? 'Rain today' : 'No rain until midnight',
    DayName.tomorrow => wet ? 'Rain tomorrow' : 'No rain tomorrow',
  };
}

/// A temperature in °C, as "9°".
String degrees(double value) => '${value.round()}°';

/// The sentence that the user reads first: when the rain starts or stops.
/// [headlineTime] gives the time of this change.
String headline(RainSummary summary, DateTime now) => switch (summary) {
  ForecastEnded() => 'Updating',
  NoRain(:final until) => 'No rain for ${_minutes(until.difference(now))}',
  RainNow(stops: final stops?) =>
    'Rain stops in ${_minutes(stops.difference(now))}',
  RainNow(:final until) => 'Rain for ${_minutes(until.difference(now))}',
  RainSoon(:final starts) => 'Rain in ${_minutes(starts.difference(now))}',
};

/// The time of the change of the headline, shown beside it.
DateTime? headlineTime(RainSummary summary) => switch (summary) {
  ForecastEnded() => null,
  NoRain(:final until) || RainNow(stops: null, :final until) => until,
  RainNow(stops: final stops?) => stops,
  RainSoon(:final starts) => starts,
};

/// [headlineTime] for a screen reader: a time to the end, or the time of a
/// change.
String headlineTimeWords(RainSummary summary, DateTime time) =>
    switch (summary) {
      NoRain() || RainNow(stops: null) => 'until ${clock(time)}',
      _ => 'at ${clock(time)}',
    };

/// The name of [level], with a capital letter.
String levelName(RainLevel level) => switch (level) {
  RainLevel.dry => 'Dry',
  RainLevel.heavy => 'Heavy',
  RainLevel.light => 'Light',
  RainLevel.moderate => 'Moderate',
};

/// The problem of [error] for the user: what happened, then what to do.
String problem(Object error) => switch (error) {
  LocationOff() => 'The location of the phone is off. Turn it on.',
  LocationRefused() =>
    'Meteok needs your location to show the rain where you are.',
  MeteoFranceError(statusCode: 401 || 403) =>
    'Météo-France refused the request. Meteok may need an update.',
  NoPosition() => "Can't find where you are. Go near a window, then try again.",
  NoRainForecastHere() =>
    'Météo-France has no rain forecast here. It covers France only.',
  _ => "Can't get the forecast. Check the connection, then try again.",
};

/// One rain with its hours, as "11:00 to 14:00, light rain". Only "From 11:00"
/// for a rain that lasts to [until], the end of the forecast: it can go on.
String rainPeriod(RainStep rain, {DateTime? until}) {
  final hours = rain.end == until
      ? 'From ${clock(rain.start)}'
      : '${clock(rain.start)} to ${clock(rain.end)}';
  return '$hours, ${levelName(rain.level).toLowerCase()} rain';
}

/// The temperatures of a day for a screen reader.
String rangeWords(TemperatureRange range) =>
    'from ${range.lowest.round()} to ${range.highest.round()} degrees';

/// The rain of [steps] for a screen reader: one part for each change.
String timelineWords(List<RainStep> steps) {
  final parts = <String>[];
  for (final (i, step) in steps.indexed) {
    final next = i + 1 == steps.length ? null : steps[i + 1];
    final gap = next != null && next.start.isAfter(step.end);
    if (!gap && next?.level == step.level) continue;
    final name = step.level == RainLevel.dry
        ? 'dry'
        : '${levelName(step.level).toLowerCase()} rain';
    parts.add('$name until ${clock(step.end)}');
    if (gap) parts.add('not known until ${clock(next.start)}');
  }
  return 'From ${clock(steps.first.start)}: ${parts.join(', ')}';
}

/// "10 min": at least 1, because the event is still to come.
String _minutes(Duration duration) {
  final minutes = (duration.inSeconds / 60).round();
  return '${minutes < 1 ? 1 : minutes} min';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

/// The days of the app, in the order of time.
enum DayName { today, tomorrow }
