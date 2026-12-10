/// The place of the phone, from the location service of Android.
library;

import 'package:geolocator/geolocator.dart';

/// The longest wait for a position.
const placeTimeout = Duration(seconds: 20);

typedef Place = ({double latitude, double longitude});

/// The place of the phone now. It asks for the permission when Android
/// can still show the question.
Future<Place> currentPlace() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw const LocationOff();
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.deniedForever) {
    throw const LocationRefused(forever: true);
  }
  if (permission == LocationPermission.denied) {
    throw const LocationRefused(forever: false);
  }
  // A shower is 1 to 3 km wide: a position to about 100 m is enough.
  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.medium,
      timeLimit: placeTimeout,
    ),
  );
  return (latitude: position.latitude, longitude: position.longitude);
}

/// Opens the settings of the app, where the user can give the permission.
Future<void> openAppSettings() => Geolocator.openAppSettings();

/// Opens the location settings of the phone.
Future<void> openLocationSettings() => Geolocator.openLocationSettings();

/// Why the app has no place.
sealed class LocationProblem implements Exception {
  const LocationProblem();
}

/// The location service of the phone is off.
final class LocationOff extends LocationProblem {
  const LocationOff();
}

/// The user refused the permission. If [forever], Android shows no more
/// question: only the settings of the app can change it.
final class LocationRefused extends LocationProblem {
  const LocationRefused({required this.forever});

  final bool forever;
}
