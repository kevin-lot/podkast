/// The rain and the temperature of one day: today or tomorrow.
library;

import 'package:material_ui/material_ui.dart';

import '../rain/hourly_forecast.dart';
import '../rain/rain_forecast.dart';
import 'rain_icons.dart';
import 'rain_parts.dart';
import 'rain_words.dart';

/// The graph of [day], from midnight to midnight, with the hours and their
/// temperatures under it.
class DayTimeline extends StatelessWidget {
  const DayTimeline({super.key, required this.day, required this.now});

  final DayForecast day;

  final DateTime now;

  /// Midnight, 6:00, 12:00, 18:00 and midnight.
  List<DateTime> get _marks => [
    for (var hour = 0; hour <= 24; hour += 6)
      DateTime(day.start.year, day.start.month, day.start.day, hour),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final known = day.steps.firstOrNull?.start ?? day.end;
    return Semantics(
      container: true,
      label: day.steps.isEmpty ? null : timelineWords(day.steps),
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: RainBar.maxHeight,
              child: Row(
                crossAxisAlignment: .end,
                children: [
                  // The hours that passed keep their place.
                  if (known.isAfter(day.start))
                    Spacer(flex: known.difference(day.start).inMinutes),
                  for (final step in day.steps)
                    Expanded(
                      flex: step.length.inMinutes,
                      child: RainBar(
                        level: step.level,
                        past: !step.end.isAfter(now),
                      ),
                    ),
                ],
              ),
            ),
            Divider(color: colors.outline, height: 1, thickness: 1),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: .start,
              mainAxisAlignment: .spaceBetween,
              children: [
                for (final time in _marks)
                  _Mark(
                    temperature: day.temperatures[time.toUtc()],
                    time: time,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The rain of [day]: a sentence, each rain with its hours, and the graph.
class DayView extends StatelessWidget {
  const DayView({
    super.key,
    required this.day,
    required this.name,
    required this.now,
    required this.place,
    required this.updated,
  });

  final DayForecast day;

  final DayName name;

  final DateTime now;

  final String place;

  final DateTime updated;

  @override
  Widget build(BuildContext context) {
    final rain = day.rainAfter(now);
    final level = rain.fold(
      RainLevel.dry,
      (level, step) => level.stronger(step.level),
    );
    return Column(
      crossAxisAlignment: .start,
      children: [
        PlaceLine(place: place, updated: updated),
        const SizedBox(height: 32),
        Headline(
          chip: switch (day.range) {
            final range? => InfoChip(
              icon: Icons.thermostat,
              text: '${degrees(range.lowest)} / ${degrees(range.highest)}',
              words: rangeWords(range),
            ),
            null => null,
          },
          icon: level.isWet ? Icons.umbrella : Icons.wb_cloudy_outlined,
          level: level,
          text: dayHeadline(day, name, now),
        ),
        for (final step in rain)
          LevelLine(level: step.level, text: rainPeriod(step)),
        const SizedBox(height: 32),
        DayTimeline(day: day, now: now),
        const SizedBox(height: 16),
        const RainLegend(),
      ],
    );
  }
}

/// An hour under the graph, with its temperature when it is known.
class _Mark extends StatelessWidget {
  const _Mark({required this.temperature, required this.time});

  final double? temperature;

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final text = TextTheme.of(context);
    final colors = ColorScheme.of(context);
    return Column(
      children: [
        Text(
          clock(time),
          style: text.labelMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        if (temperature case final temperature?)
          Text(degrees(temperature), style: text.labelLarge),
      ],
    );
  }
}
