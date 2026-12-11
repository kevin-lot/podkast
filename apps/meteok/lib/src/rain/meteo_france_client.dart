/// The rain forecast of the next hour from Météo-France. The only file that
/// knows its address, its token and its format.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../place.dart';
import 'rain_forecast.dart';

/// The token of the Météo-France app, public in the library meteofrance-api.
/// Not an official API: Météo-France can change or block it.
const meteoFranceAppToken = '__Wj7dVSTjV9YGu1guveLyDq0g7S7TfTjaHBTPTpO0kj8__';

/// The longest wait for an answer.
const meteoFranceTimeout = Duration(seconds: 20);

/// The length of the last step: the API gives only the start of each step.
const _lastStepLength = Duration(minutes: 10);

final _rainUrl = Uri.https('webservice.meteofrance.com', '/v3/rain');

/// Reads the JSON answer of the rain API.
RainForecast parseRain(Object? json) {
  if (json case {
    'properties': {
      'forecast': final List<Object?> items,
      'name': final String place,
      'rain_product_available': final int available,
    },
    'update_time': final String updated,
  }) {
    final starts = [for (final item in items) _start(item)];
    if (starts.isEmpty) throw const FormatException('No step');
    return RainForecast(
      // At 0, the steps still hold radar data: tried in the rain on
      // 2026-12-10. Home Assistant also ignores this flag.
      flagged: available != 1,
      place: place,
      steps: [
        for (final (i, item) in items.indexed)
          RainStep(
            end: i + 1 < starts.length
                ? starts[i + 1]
                : starts[i].add(_lastStepLength),
            level: _level(item),
            start: starts[i],
          ),
      ],
      updated: DateTime.parse(updated),
    );
  }
  throw const FormatException('Not a rain forecast');
}

RainLevel _level(Object? item) => switch (item) {
  {'rain_intensity': 1} => RainLevel.dry,
  {'rain_intensity': 2} => RainLevel.light,
  {'rain_intensity': 3} => RainLevel.moderate,
  {'rain_intensity': 4} => RainLevel.heavy,
  _ => throw const FormatException('Unknown rain intensity'),
};

DateTime _start(Object? item) => switch (item) {
  {'time': final String time} => DateTime.parse(time),
  _ => throw const FormatException('A step without a time'),
};

/// The rain API of the Météo-France app: a point, not a map to cut. It is
/// private and has no documentation (design/meteok/decision).
class MeteoFranceClient {
  MeteoFranceClient(this._http, {required this._token});

  final http.Client _http;

  final String _token;

  /// The rain of the next hour at [place].
  Future<RainForecast> rain(Place place) async {
    // Never in an error or a log: the address holds the token.
    final url = _rainUrl.replace(
      queryParameters: {
        'lang': 'en',
        'lat': '${place.latitude}',
        'lon': '${place.longitude}',
        'token': _token,
      },
    );
    final http.Response response;
    try {
      response = await _http.get(url).timeout(meteoFranceTimeout);
    } on http.ClientException {
      // Its text holds the address, thus the token.
      throw const MeteoFranceUnreachable();
    }
    // The API answers 400 to a place outside its radars.
    if (response.statusCode == 400) throw const NoRainForecastHere();
    if (response.statusCode != 200) {
      throw MeteoFranceError(response.statusCode);
    }
    return parseRain(jsonDecode(utf8.decode(response.bodyBytes)));
  }
}

/// An answer of Météo-France that is not a forecast.
class MeteoFranceError implements Exception {
  const MeteoFranceError(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'MeteoFranceError: HTTP $statusCode';
}

/// No answer from Météo-France: no network, or the server is down.
class MeteoFranceUnreachable implements Exception {
  const MeteoFranceUnreachable();
}

/// No rain forecast at this place: Météo-France covers France and the
/// places near it.
class NoRainForecastHere implements Exception {
  const NoRainForecastHere();
}
