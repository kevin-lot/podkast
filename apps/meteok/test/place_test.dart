import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:meteok/src/place.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

void main() {
  test(
    'a reading during the permission dialog waits for the same dialog',
    () async {
      final geolocator = _FakeGeolocator();
      GeolocatorPlatform.instance = geolocator;
      final first = currentPlace();
      final second = currentPlace();
      await pumpEventQueue();
      expect(geolocator.requests, 1);
      geolocator.answer.complete(LocationPermission.whileInUse);
      expect(await first, (latitude: 48.86, longitude: 2.35));
      expect(await second, (latitude: 48.86, longitude: 2.35));
    },
  );

  test(
    'a position that does not come: no position, not a network error',
    () async {
      GeolocatorPlatform.instance = _FakeGeolocator(
        permission: LocationPermission.whileInUse,
        position: () => throw TimeoutException('No fix'),
      );
      await expectLater(currentPlace(), throwsA(isA<NoPosition>()));
    },
  );
}

class _FakeGeolocator extends GeolocatorPlatform
    with MockPlatformInterfaceMixin {
  _FakeGeolocator({
    this.permission = LocationPermission.denied,
    Position Function()? position,
  }) : _position = position ?? _paris;

  final answer = Completer<LocationPermission>();
  var requests = 0;

  final LocationPermission permission;
  final Position Function() _position;

  static Position _paris() => Position(
    accuracy: 50,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    latitude: 48.86,
    longitude: 2.35,
    speed: 0,
    speedAccuracy: 0,
    timestamp: DateTime(2026),
  );

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => _position();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> requestPermission() {
    requests++;
    return answer.future;
  }
}
