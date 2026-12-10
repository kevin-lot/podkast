/// Rain forecasts for the tests, in the format of Météo-France.
library;

import 'package:meteok/src/rain/rain_forecast.dart';

/// The time of the first step of [rainJson].
final firstStep = DateTime.utc(2026, 12, 10, 14, 30);

/// A forecast with [levels] for its steps: 6 of 5 min, then 10 min each.
RainForecast forecast(List<RainLevel> levels) => RainForecast(
  place: 'Paris',
  steps: [
    for (final (i, level) in levels.indexed)
      RainStep(end: stepStart(i + 1), level: level, start: stepStart(i)),
  ],
  updated: firstStep.subtract(const Duration(minutes: 15)),
);

/// The JSON of the rain API, with the intensities [levels] (1 to 4).
Map<String, Object?> rainJson(List<int> levels, {int available = 1}) => {
  'geometry': {
    'coordinates': [2.35, 48.86],
    'type': 'Point',
  },
  'properties': {
    'altitude': 36,
    'confidence': 0,
    'country': 'FR - France',
    'forecast': [
      for (final (i, level) in levels.indexed)
        {
          'rain_intensity': level,
          'rain_intensity_description': 'A description',
          'time': stepStart(i).toIso8601String(),
        },
    ],
    'french_department': '75',
    'name': 'Paris 4e',
    'rain_product_available': available,
    'timezone': 'Europe/Paris',
  },
  'type': 'Feature',
  'update_time': firstStep
      .subtract(const Duration(minutes: 15))
      .toIso8601String(),
};

/// The start of step [i], as in the answers of the API.
DateTime stepStart(int i) =>
    firstStep.add(Duration(minutes: i <= 6 ? i * 5 : 30 + (i - 6) * 10));
