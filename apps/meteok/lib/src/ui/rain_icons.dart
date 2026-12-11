/// The icons of the rain screen: the state, the level and the time.
library;

import 'package:material_ui/material_ui.dart';

import '../rain/rain_forecast.dart';
import 'rain_words.dart';

/// The color of [level]. Stronger rain is darker in light mode and lighter
/// in dark mode: it stands out more from the page.
Color levelColor(RainLevel level, ColorScheme colors) =>
    switch ((level, colors.brightness)) {
      (RainLevel.dry, _) => colors.outlineVariant,
      (RainLevel.heavy, Brightness.dark) => const Color(0xFFB5D4F4),
      (RainLevel.heavy, Brightness.light) => const Color(0xFF0C447C),
      (RainLevel.light, Brightness.dark) => const Color(0xFF185FA5),
      (RainLevel.light, Brightness.light) => const Color(0xFF85B7EB),
      (RainLevel.moderate, _) => const Color(0xFF378ADD),
    };

/// The icon of the headline: a cloud with no rain, an umbrella for the
/// rain to come, a drop for the rain now.
IconData summaryIcon(RainSummary summary) => switch (summary) {
  ForecastEnded() => Icons.update,
  NoRain() => Icons.wb_cloudy_outlined,
  RainNow() => Icons.water_drop,
  RainSoon() => Icons.umbrella,
};

/// The level of [summary]: the rain to come or the rain now.
RainLevel summaryLevel(RainSummary summary) => switch (summary) {
  ForecastEnded() || NoRain() => RainLevel.dry,
  RainNow(:final level) || RainSoon(:final level) => level,
};

/// [level] as icons in its color: a cloud when dry, then 1 drop for light
/// rain, 2 for moderate and 3 for heavy.
class LevelIcon extends StatelessWidget {
  const LevelIcon({super.key, required this.level, this.size = 16});

  final RainLevel level;

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = levelColor(level, ColorScheme.of(context));
    return ExcludeSemantics(
      child: switch (level) {
        RainLevel.dry => Icon(
          Icons.wb_cloudy_outlined,
          color: ColorScheme.of(context).onSurfaceVariant,
          size: size,
        ),
        _ => Row(
          mainAxisSize: .min,
          children: [
            for (var i = 0; i < level.index; i++)
              Icon(Icons.water_drop, color: color, size: size),
          ],
        ),
      },
    );
  }
}

/// The time of the headline, beside it: a clock and the time.
class TimeChip extends StatelessWidget {
  const TimeChip({super.key, required this.summary, required this.time});

  final RainSummary summary;

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Semantics(
      label: headlineTimeWords(summary, time),
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: .circular(16),
            color: colors.secondaryContainer,
          ),
          child: Padding(
            padding: const .symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: .min,
              children: [
                Icon(
                  Icons.schedule,
                  color: colors.onSecondaryContainer,
                  size: 18,
                ),
                const SizedBox(width: 4),
                Text(
                  clock(time),
                  style: TextTheme.of(context).titleMedium
                      ?.copyWith(color: colors.onSecondaryContainer),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
