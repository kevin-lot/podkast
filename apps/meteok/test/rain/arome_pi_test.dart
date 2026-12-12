import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:meteok/src/rain/arome_pi.dart';

import '../blank_tiles.dart';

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
      'height': '509',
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

  test('the pixels are square in degrees: the WMS fills the image', () {
    // The map of a phone at Bordeaux: 364 × 280 on the screen.
    final address = aromePiImage(
      north: const LatLng(45.07, -0.08),
      south: const LatLng(44.6, -1.08),
      time: DateTime.utc(2026, 12, 11, 23, 15),
      width: 728,
    );
    expect(address.queryParameters['width'], '728');
    expect(address.queryParameters['height'], '342');
  });

  test('a thin zone keeps one pixel of height', () {
    final address = aromePiImage(
      north: const LatLng(44.01, 1),
      south: const LatLng(44, 0),
      time: DateTime.utc(2026, 12, 11, 23, 15),
      width: 10,
    );
    expect(address.queryParameters['height'], '1');
  });

  test('a local time goes to the WMS in UTC', () {
    final time = DateTime.utc(2026, 12, 11, 23, 15).toLocal();
    final address = aromePiImage(
      north: const LatLng(1, 1),
      south: const LatLng(0, 0),
      time: time,
      width: 1,
    );
    expect(address.queryParameters['time'], '2026-12-11T23:15:00Z');
  });

  test('a refused connection: a new try gets the image', () async {
    var tries = 0;
    final client = AromePiClient(
      MockClient((request) async {
        tries++;
        if (tries == 1) throw http.ClientException('Connection refused');
        return blankRain(request);
      }),
      key: 'a-key',
    );
    expect(await client.image(Uri.parse('https://example.com')), isNotEmpty);
    expect(tries, 2);
  });

  test('an image that is cut or empty is not an image', () async {
    final full = blankRain(http.Request('GET', Uri())).bodyBytes;
    for (final bytes in [<int>[], full.sublist(0, full.length - 4)]) {
      final client = AromePiClient(
        MockClient(
          (_) async => http.Response.bytes(
            bytes,
            200,
            headers: {'content-type': 'image/png'},
          ),
        ),
        key: 'a-key',
      );
      await expectLater(
        client.image(Uri.parse('https://example.com')),
        throwsFormatException,
      );
    }
  });

  test('an error as a text, with the status 200, is not an image', () async {
    final client = AromePiClient(
      MockClient(
        (_) async => http.Response(
          '<ServiceExceptionReport/>',
          200,
          headers: {'content-type': 'text/xml'},
        ),
      ),
      key: 'a-key',
    );
    await expectLater(
      client.image(Uri.parse('https://example.com')),
      throwsFormatException,
    );
  });

  test('a refused key: 401 or 403 only', () async {
    for (final (status, refused) in [
      (200, false),
      (401, true),
      (403, true),
      (500, false),
    ]) {
      final client = AromePiClient(
        MockClient((_) async => http.Response('', status)),
        key: 'a-key',
      );
      expect(await client.refusesKey(DateTime(2026)), refused);
    }
  });
}
