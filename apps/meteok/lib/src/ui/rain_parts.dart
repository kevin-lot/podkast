/// The parts that the views of the rain share.
library;

import 'package:material_ui/material_ui.dart';

import '../rain/rain_forecast.dart';
import 'rain_icons.dart';
import 'rain_words.dart';

/// What the user reads first: an icon, a sentence and a fact beside it.
class Headline extends StatelessWidget {
  const Headline({
    super.key,
    required this.icon,
    required this.level,
    required this.text,
    this.chip,
  });

  final InfoChip? chip;

  final IconData icon;

  /// The level of the rain: it gives the color of the icon.
  final RainLevel level;

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Row(
      children: [
        Icon(
          icon,
          color: level.isWet ? levelColor(level, colors) : colors.primary,
          size: 32,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: TextTheme.of(context).headlineMedium),
        ),
        if (chip case final chip?) ...[const SizedBox(width: 8), chip],
      ],
    );
  }
}

/// The name of the place, and the time of its forecast.
class PlaceLine extends StatelessWidget {
  const PlaceLine({super.key, required this.place, required this.updated});

  final String place;

  final DateTime updated;

  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context).onSurfaceVariant;
    final style = TextTheme.of(context).labelLarge?.copyWith(color: color);
    return Row(
      children: [
        Icon(Icons.place_outlined, color: color, size: 18),
        const SizedBox(width: 4),
        Expanded(
          child: Text(place, overflow: .ellipsis, style: style),
        ),
        Text('Updated ${clock(updated)}', style: style),
      ],
    );
  }
}

/// The bar of one step: its height and its color are the level.
class RainBar extends StatelessWidget {
  const RainBar({super.key, required this.level, required this.past});

  /// The height of a bar of heavy rain.
  static const maxHeight = 120.0;

  final RainLevel level;

  final bool past;

  double get _height => switch (level) {
    // A thin line: a dry step still shows its place in the graph.
    RainLevel.dry => 4,
    RainLevel.heavy => maxHeight,
    RainLevel.light => maxHeight * 0.35,
    RainLevel.moderate => maxHeight * 0.65,
  };

  @override
  Widget build(BuildContext context) {
    final color = levelColor(level, ColorScheme.of(context));
    return Padding(
      padding: const .symmetric(horizontal: 1),
      child: AnimatedContainer(
        decoration: BoxDecoration(
          borderRadius: const .vertical(top: .circular(4)),
          color: past ? color.withValues(alpha: 0.35) : color,
        ),
        duration: const Duration(milliseconds: 300),
        height: _height,
      ),
    );
  }
}

/// The icon and the name of each level.
class RainLegend extends StatelessWidget {
  const RainLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final style = TextTheme.of(context).labelMedium
        ?.copyWith(color: ColorScheme.of(context).onSurfaceVariant);
    return ExcludeSemantics(
      child: Wrap(
        runSpacing: 4,
        spacing: 16,
        children: [
          for (final level in RainLevel.values)
            Row(
              mainAxisSize: .min,
              children: [
                LevelIcon(level: level),
                const SizedBox(width: 4),
                Text(levelName(level), style: style),
              ],
            ),
        ],
      ),
    );
  }
}

/// One line under the headline for each rain: its level and its hours.
class RainPeriods extends StatelessWidget {
  const RainPeriods({super.key, required this.rain, this.until});

  final List<RainStep> rain;

  /// The end of the forecast: see [rainPeriod].
  final DateTime? until;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final step in rain)
        _LevelLine(
          level: step.level,
          text: rainPeriod(step, until: until),
        ),
    ],
  );
}

class _LevelLine extends StatelessWidget {
  const _LevelLine({required this.level, required this.text});

  final RainLevel level;

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(top: 8),
    child: Row(
      children: [
        // Under the icon of the headline. Three drops must fit.
        SizedBox(
          width: 44,
          child: Align(
            alignment: .centerLeft,
            child: LevelIcon(level: level),
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: TextTheme.of(context).bodyLarge
                ?.copyWith(color: ColorScheme.of(context).onSurfaceVariant),
          ),
        ),
      ],
    ),
  );
}
