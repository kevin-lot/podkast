import 'package:flutter_test/flutter_test.dart';
import 'package:meteok/src/place.dart';
import 'package:meteok/src/rain/meteo_france_client.dart';
import 'package:meteok/src/rain/rain_forecast.dart';
import 'package:meteok/src/ui/rain_words.dart';

import '../forecasts.dart';

void main() {
  final now = firstStep.add(const Duration(minutes: 2));

  test('rain soon: in how many minutes, how strong, how long', () {
    final summary = RainSoon(
      level: RainLevel.moderate,
      starts: stepStart(2),
      stops: stepStart(6),
    );
    expect(headline(summary, now), 'Rain in 8 min');
    expect(detail(summary), 'Moderate rain for 20 min, then dry');
  });

  test('rain soon until the end of the hour', () {
    final summary = RainSoon(level: RainLevel.light, starts: stepStart(2));
    expect(detail(summary), 'Light rain until the end of the hour');
  });

  test('rain now: when it stops, and when it comes again', () {
    final summary = RainNow(
      again: stepStart(7),
      level: RainLevel.heavy,
      stops: stepStart(3),
      until: stepStart(9),
    );
    expect(headline(summary, now), 'Rain stops in 13 min');
    expect(detail(summary), 'Heavy rain now, again at ${clock(stepStart(7))}');
  });

  test('rain now to the end of the forecast: until its end, not "an hour"', () {
    final summary = RainNow(level: RainLevel.light, until: stepStart(9));
    expect(headline(summary, now), 'Rain for 58 min');
    expect(headlineTime(summary), stepStart(9));
    expect(
      headlineTimeWords(summary, stepStart(9)),
      'until ${clock(stepStart(9))}',
    );
    expect(detail(summary), 'Light rain now');
  });

  test('no rain: for how long, and the time beside', () {
    final summary = NoRain(until: stepStart(9));
    expect(headline(summary, now), 'No rain for 58 min');
    expect(headlineTime(summary), stepStart(9));
    expect(
      headlineTimeWords(summary, stepStart(9)),
      'until ${clock(stepStart(9))}',
    );
    expect(detail(summary), 'Dry to the end of the forecast');
  });

  test('the time beside the headline: when the rain starts or stops', () {
    final soon = RainSoon(level: RainLevel.light, starts: stepStart(2));
    expect(headlineTime(soon), stepStart(2));
    expect(headlineTimeWords(soon, stepStart(2)), 'at ${clock(stepStart(2))}');
    final stopping = RainNow(
      level: RainLevel.heavy,
      stops: stepStart(3),
      until: stepStart(9),
    );
    expect(headlineTime(stopping), stepStart(3));
    expect(headlineTime(const ForecastEnded()), isNull);
  });

  test('less than one minute to wait: 1 min, never 0', () {
    final summary = RainSoon(level: RainLevel.light, starts: now);
    expect(headline(summary, now), 'Rain in 1 min');
  });

  test('the clock has two digits for the hours and the minutes', () {
    expect(clock(DateTime(2026, 1, 1, 7, 5)), '07:05');
  });

  test('a screen reader hears each change of the rain', () {
    final steps = forecast([
      RainLevel.dry,
      RainLevel.dry,
      RainLevel.light,
      RainLevel.light,
      RainLevel.dry,
      RainLevel.dry,
      RainLevel.dry,
      RainLevel.dry,
      RainLevel.dry,
    ]).steps;
    expect(
      timelineWords(steps),
      'From ${clock(stepStart(0))}: dry until ${clock(stepStart(2))}, '
      'light rain until ${clock(stepStart(4))}, '
      'dry until ${clock(stepStart(9))}',
    );
  });

  test('each problem tells the user what to do', () {
    expect(problem(const LocationOff()), contains('Turn it on'));
    expect(problem(const LocationRefused(forever: true)), contains('location'));
    expect(problem(const NoRainForecastHere()), contains('covers France'));
    expect(problem(const MeteoFranceError(500)), contains('try again'));
    expect(problem(const MeteoFranceUnreachable()), contains('connection'));
    expect(problem(const NoPosition()), contains("Can't find where you are"));
  });

  test('a refused token is not a problem of connection', () {
    for (final code in [401, 403]) {
      expect(problem(MeteoFranceError(code)), contains('refused the request'));
    }
  });
}
