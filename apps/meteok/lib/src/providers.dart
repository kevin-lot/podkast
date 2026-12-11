/// The state of the app: the place and its rain forecast.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'place.dart';
import 'rain/meteo_france_client.dart';
import 'rain/rain_forecast.dart';

/// The time now. Tests give a fixed time.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// The token of the rain API, given to the build (`--dart-define`). Never
/// in the repository.
final meteoFranceTokenProvider = Provider<String>(
  (ref) => const String.fromEnvironment('METEO_FRANCE_TOKEN'),
);

final placeProvider = FutureProvider<Place>((ref) => currentPlace());

final rainProvider = FutureProvider<RainForecast>((ref) async {
  final token = ref.watch(meteoFranceTokenProvider);
  if (token.isEmpty) throw const MissingToken();
  final place = await ref.watch(placeProvider.future);
  return MeteoFranceClient(
    ref.watch(httpClientProvider),
    token: token,
  ).rain(place);
});

/// No retry: the user starts it, and a retry of the location permission
/// shows its question again.
Duration? noRetry(int retryCount, Object error) => null;

/// The build has no token for the rain API.
class MissingToken implements Exception {
  const MissingToken();
}
