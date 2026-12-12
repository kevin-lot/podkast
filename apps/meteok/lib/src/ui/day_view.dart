/// The rain and the temperature of one day: today or tomorrow.
library;

import 'dart:math' as math;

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

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: day.steps.isEmpty ? null : timelineWords(day.steps),
    child: ExcludeSemantics(
      child: Column(
        children: [
          SizedBox(
            height: RainBar.maxHeight,
            child: Row(crossAxisAlignment: .end, children: _bars()),
          ),
          Divider(
            color: ColorScheme.of(context).outline,
            height: 1,
            thickness: 1,
          ),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: .start, children: _marks()),
        ],
      ),
    ),
  );

  /// A bar for each step. The hours with no step keep their place: the ones
  /// that passed, and the ones that Météo-France does not give.
  List<Widget> _bars() {
    final bars = <Widget>[];
    var known = day.start;
    void gapTo(DateTime time) {
      final gap = time.difference(known).inMinutes;
      if (gap > 0) bars.add(Spacer(flex: gap));
    }

    for (final step in day.steps) {
      gapTo(step.start);
      bars.add(
        Expanded(
          flex: step.length.inMinutes,
          child: RainBar(level: step.level, past: !step.end.isAfter(now)),
        ),
      );
      known = step.end;
    }
    gapTo(day.end);
    return bars;
  }

  /// Midnight, 6:00, 12:00, 18:00 and midnight, each one under its bar: its
  /// part of the width goes to the middle of the time before the next one.
  List<Widget> _marks() {
    final times = [
      for (var hour = 0; hour <= 24; hour += 6)
        DateTime(day.start.year, day.start.month, day.start.day, hour),
    ];
    return [
      for (final (i, time) in times.indexed)
        Expanded(
          flex: times[math.min(i + 1, times.length - 1)]
              .difference(times[math.max(i - 1, 0)])
              .inMinutes,
          child: Align(
            alignment: switch (time) {
              _ when i == 0 => .topLeft,
              _ when i + 1 == times.length => .topRight,
              _ => .topCenter,
            },
            heightFactor: 1,
            // A large text must not go over its neighbours.
            child: FittedBox(
              fit: .scaleDown,
              child: _Mark(
                temperature: day.temperatures[time.toUtc()],
                time: time,
              ),
            ),
          ),
        ),
    ];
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
    final rain = day.steps.rainAfter(now);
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
        RainPeriods(rain: rain),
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
