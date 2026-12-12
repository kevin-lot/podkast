/// The rain map of AROME-PI, the immediate forecast of Météo-France: this
/// file knows the address, the layer and the steps of the WMS.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';

import 'meteo_france_client.dart';

/// The header of the key of the API portal. Never in the address: an error
/// shows the address.
const aromePiKeyHeader = 'apikey';

/// The rain rate, in the colors of a radar.
const _layer = 'TOTAL_PRECIPITATION_RATE__GROUND_OR_WATER_SURFACE';

const _pngEnd = [0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82];

const _pngStart = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

/// AROME-PI gives a step each 15 minutes.
const _step = Duration(minutes: 15);

const _style = 'RFLCTVT_MAX__GROUND__SHADING';

final _getMap = Uri.parse(
  'https://public-api.meteofrance.fr/public/aromepi/1.0/wms/'
  'MF-NWP-HIGHRES-AROMEPI-001-FRANCE-WMS/GetMap',
);

/// The rain at [time] from [south] west to [north] east, [width] pixels wide.
/// No run in the address: the WMS gives the last run.
Uri aromePiImage({
  required LatLng north,
  required LatLng south,
  required DateTime time,
  required int width,
}) => _getMap.replace(
  queryParameters: {
    // WMS 1.3.0 in EPSG:4326: the latitude first.
    'bbox': [
      south.latitude,
      south.longitude,
      north.latitude,
      north.longitude,
    ].join(','),
    'crs': 'EPSG:4326',
    'format': 'image/png',
    'height': '${_height(north: north, south: south, width: width)}',
    'layers': _layer,
    'request': 'GetMap',
    'service': 'WMS',
    'styles': _style,
    'time': _wmsTime(time),
    'transparent': 'true',
    'version': '1.3.0',
    'width': '$width',
  },
);

/// The steps of the next hour: the step of [now], then each 15 minutes to
/// one hour after it.
List<DateTime> aromePiSteps(DateTime now) {
  final utc = now.toUtc();
  final first = DateTime.utc(
    utc.year,
    utc.month,
    utc.day,
    utc.hour,
    utc.minute - utc.minute % _step.inMinutes,
  );
  return [for (var i = 0; i <= 4; i++) first.add(_step * i)];
}

/// The WMS draws as many pixels for a degree of latitude as of longitude.
/// With another height, it leaves a part of the image empty.
int _height({
  required LatLng north,
  required LatLng south,
  required int width,
}) {
  final degrees = north.latitude - south.latitude;
  final pixels = width * degrees / (north.longitude - south.longitude);
  return math.max(1, pixels.round());
}

/// [bytes] are a full PNG: its first 8 bytes and its last part, IEND. An image
/// that is cut or empty would look like dry weather.
bool _isPng(Uint8List bytes) =>
    bytes.length > _pngStart.length + _pngEnd.length &&
    listEquals(bytes.sublist(0, _pngStart.length), _pngStart) &&
    listEquals(bytes.sublist(bytes.length - _pngEnd.length), _pngEnd);

/// "2026-12-11T23:00:00Z": the format of the times of the WMS.
String _wmsTime(DateTime time) =>
    '${time.toUtc().toIso8601String().substring(0, 19)}Z';

/// The images of AROME-PI, with the key of the user.
class AromePiClient {
  /// The server refuses some of the connections that open at the same time,
  /// as for the steps of the map: a new try gets the image.
  AromePiClient(http.Client client, {required this._key})
    : _http = RetryClient(
        client,
        whenError: (error, _) => error is http.ClientException,
      );

  final http.Client _http;

  final String _key;

  /// The image at [address], from [aromePiImage].
  Future<Uint8List> image(Uri address) async {
    final response = await _get(address);
    if (response.statusCode != 200) {
      throw MeteoFranceError(response.statusCode);
    }
    final image = response.bodyBytes;
    // A WMS can also give its errors as a text, with the status 200.
    if (!_isPng(image)) throw const FormatException('Not an image');
    return image;
  }

  /// Météo-France refuses the key, at [now].
  Future<bool> refusesKey(DateTime now) async {
    // The smallest image: only the answer of Météo-France is necessary.
    final response = await _get(
      aromePiImage(
        north: const LatLng(46.1, 2.1),
        south: const LatLng(46, 2),
        time: aromePiSteps(now).first,
        width: 1,
      ),
    );
    return response.statusCode == 401 || response.statusCode == 403;
  }

  Future<http.Response> _get(Uri address) => _http
      .get(address, headers: {aromePiKeyHeader: _key})
      .timeout(meteoFranceTimeout);
}
