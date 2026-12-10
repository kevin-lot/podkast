import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meteok/src/rain/meteo_france_client.dart';
import 'package:meteok/src/rain/rain_forecast.dart';

import '../forecasts.dart';

const _place = (latitude: 48.86, longitude: 2.35);

void main() {
  test('the answer gives the steps, their lengths and their levels', () {
    final forecast = parseRain(rainJson([1, 2, 3, 4, 1, 1, 1, 1, 2]));
    expect(forecast.place, 'Paris 4e');
    expect(forecast.updated, firstStep.subtract(const Duration(minutes: 15)));
    expect(forecast.steps.map((s) => s.level).take(4), [
      RainLevel.dry,
      RainLevel.light,
      RainLevel.moderate,
      RainLevel.heavy,
    ]);
    expect(forecast.steps.map((s) => s.length.inMinutes), [
      5, 5, 5, 5, 5, 5, 10, 10, 10, //
    ]);
    expect(forecast.steps.last.end, stepStart(9));
  });

  test('the product flagged as not available: the steps stay, flagged', () {
    final forecast = parseRain(rainJson([3, 3, 2, 1], available: 0));
    expect(forecast.flagged, isTrue);
    expect(forecast.steps.first.level, RainLevel.moderate);
    expect(parseRain(rainJson([1])).flagged, isFalse);
  });

  test('HTTP 400, a place outside the radars: no forecast here', () async {
    final client = MeteoFranceClient(
      MockClient((_) async => http.Response('Bad Request', 400)),
      token: 'a-token',
    );
    await expectLater(client.rain(_place), throwsA(isA<NoRainForecastHere>()));
  });

  test('an unknown intensity or format is an error, not a dry step', () {
    expect(() => parseRain(rainJson([1, 5])), throwsFormatException);
    expect(() => parseRain({'type': 'Feature'}), throwsFormatException);
    expect(() => parseRain(rainJson([])), throwsFormatException);
  });

  test('the request sends the place and the token', () async {
    late Uri asked;
    final client = MeteoFranceClient(
      MockClient((request) async {
        asked = request.url;
        return http.Response(jsonEncode(rainJson(List.filled(9, 1))), 200);
      }),
      token: 'a-token',
    );
    final forecast = await client.rain(_place);
    expect(forecast.steps, hasLength(9));
    expect(asked.host, 'webservice.meteofrance.com');
    expect(asked.queryParameters, {
      'lang': 'en',
      'lat': '48.86',
      'lon': '2.35',
      'token': 'a-token',
    });
  });

  test('a network error keeps the token out of the error', () async {
    final client = MeteoFranceClient(
      MockClient(
        (request) async =>
            throw http.ClientException('Failed host lookup', request.url),
      ),
      token: 'a-token',
    );
    await expectLater(
      client.rain(_place),
      throwsA(
        isA<MeteoFranceUnreachable>().having(
          (e) => '$e',
          'text',
          isNot(contains('a-token')),
        ),
      ),
    );
  });

  test('an HTTP error keeps the token out of its text', () async {
    final client = MeteoFranceClient(
      MockClient((_) async => http.Response('Forbidden', 403)),
      token: 'a-token',
    );
    await expectLater(
      client.rain(_place),
      throwsA(
        isA<MeteoFranceError>()
            .having((e) => e.statusCode, 'statusCode', 403)
            .having((e) => '$e', 'text', isNot(contains('a-token'))),
      ),
    );
  });
}
