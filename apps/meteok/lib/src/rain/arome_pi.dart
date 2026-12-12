/// The rain map of AROME-PI, the immediate forecast of Météo-France: this
/// file knows the address, the layer and the steps of the WMS.
library;

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// The header of the key of the API portal. Never in the address: an error
/// shows the address.
const aromePiKeyHeader = 'apikey';

/// The rain rate, in the colors of a radar.
const _layer = 'TOTAL_PRECIPITATION_RATE__GROUND_OR_WATER_SURFACE';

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

/// "2026-12-11T23:00:00Z": the format of the times of the WMS.
String _wmsTime(DateTime time) =>
    '${time.toUtc().toIso8601String().substring(0, 19)}Z';
