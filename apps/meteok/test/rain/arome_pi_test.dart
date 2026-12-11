import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:meteok/src/rain/arome_pi.dart';

void main() {
  test('the steps: the quarter of now, then each 15 min for one hour', () {
    final steps = aromePiSteps(DateTime.utc(2026, 12, 11, 22, 47, 30));
    expect(steps, [
      DateTime.utc(2026, 12, 11, 22, 45),
      DateTime.utc(2026, 12, 11, 23),
      DateTime.utc(2026, 12, 11, 23, 15),
      DateTime.utc(2026, 12, 11, 23, 30),
      DateTime.utc(2026, 12, 11, 23, 45),
    ]);
    expect(steps.every((step) => step.isUtc), isTrue);
  });

  test('a step on a quarter starts there, also over midnight', () {
    final steps = aromePiSteps(DateTime.utc(2026, 12, 11, 23, 45));
    expect(steps.first, DateTime.utc(2026, 12, 11, 23, 45));
    expect(steps.last, DateTime.utc(2026, 12, 12, 0, 45));
  });

  test('the image: the rain layer at the time, latitude first', () {
    final address = aromePiImage(
      height: 560,
      north: const LatLng(49.2, 2.9),
      south: const LatLng(48.5, 1.8),
      time: DateTime.utc(2026, 12, 11, 23, 15),
      width: 800,
    );
    expect(address.host, 'public-api.meteofrance.fr');
    expect(address.path, endsWith('/GetMap'));
    expect(address.queryParameters, {
      'bbox': '48.5,1.8,49.2,2.9',
      'crs': 'EPSG:4326',
      'format': 'image/png',
      'height': '560',
      'layers': 'TOTAL_PRECIPITATION_RATE__GROUND_OR_WATER_SURFACE',
      'request': 'GetMap',
      'service': 'WMS',
      'styles': 'RFLCTVT_MAX__GROUND__SHADING',
      'time': '2026-12-11T23:15:00Z',
      'transparent': 'true',
      'version': '1.3.0',
      'width': '800',
    });
  });

  test('a local time goes to the WMS in UTC', () {
    final time = DateTime.utc(2026, 12, 11, 23, 15).toLocal();
    final address = aromePiImage(
      height: 1,
      north: const LatLng(1, 1),
      south: const LatLng(0, 0),
      time: time,
      width: 1,
    );
    expect(address.queryParameters['time'], '2026-12-11T23:15:00Z');
  });
}
