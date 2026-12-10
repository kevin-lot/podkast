/// The one screen of the app: the rain of the next hour where the phone is.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../place.dart';
import '../providers.dart';
import '../rain/rain_forecast.dart';
import 'rain_words.dart';

/// How often the forecast is read again while the screen is open: the
/// radar of Météo-France changes each 5 minutes.
const refreshPeriod = Duration(minutes: 5);

/// The height of a bar of heavy rain.
const _barHeight = 120.0;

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

/// The rain of the next hour, with a graph of its steps.
class RainScreen extends ConsumerStatefulWidget {
  const RainScreen({super.key});

  @override
  ConsumerState<RainScreen> createState() => _RainScreenState();
}

/// The graph of the steps: the width of a bar is the length of its step,
/// its height and its color are the level.
class RainTimeline extends StatelessWidget {
  const RainTimeline({super.key, required this.now, required this.steps});

  final DateTime now;

  final List<RainStep> steps;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final labels = TextTheme.of(context).labelMedium
        ?.copyWith(color: colors.onSurfaceVariant);
    return Semantics(
      container: true,
      label: timelineWords(steps),
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: _barHeight,
              child: Row(
                crossAxisAlignment: .end,
                children: [
                  for (final step in steps)
                    Expanded(
                      flex: step.length.inMinutes.clamp(1, 60),
                      child: _Bar(
                        color: levelColor(step.level, colors),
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
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(clock(steps.first.start), style: labels),
                Text(clock(steps.last.end), style: labels),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.color, required this.level, required this.past});

  final Color color;

  final RainLevel level;

  final bool past;

  double get _height => switch (level) {
    // A thin line: a dry step still shows its place in the hour.
    RainLevel.dry => 4,
    RainLevel.heavy => _barHeight,
    RainLevel.light => _barHeight * 0.35,
    RainLevel.moderate => _barHeight * 0.65,
  };

  @override
  Widget build(BuildContext context) => Padding(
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

class _Forecast extends StatelessWidget {
  const _Forecast({required this.forecast, required this.now});

  final RainForecast forecast;

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final text = TextTheme.of(context);
    final summary = forecast.summary(now);
    final wet = summary is RainNow || summary is RainSoon;
    return Column(
      crossAxisAlignment: .start,
      children: [
        Row(
          children: [
            Icon(
              Icons.place_outlined,
              color: colors.onSurfaceVariant,
              size: 18,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                forecast.place,
                overflow: .ellipsis,
                style: text.labelLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              'Updated ${clock(forecast.updated)}',
              style: text.labelLarge?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 32),
        Row(
          children: [
            Icon(
              wet ? Icons.umbrella : Icons.check_circle_outline,
              color: wet
                  ? levelColor(RainLevel.moderate, colors)
                  : colors.primary,
              size: 32,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(headline(summary, now), style: text.headlineMedium),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          detail(summary),
          style: text.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 32),
        RainTimeline(now: now, steps: forecast.steps),
        const SizedBox(height: 16),
        const _Legend(),
        if (forecast.flagged) ...[
          const SizedBox(height: 16),
          Text(
            flaggedNote,
            style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final style = TextTheme.of(context).labelMedium
        ?.copyWith(color: colors.onSurfaceVariant);
    return ExcludeSemantics(
      child: Wrap(
        runSpacing: 4,
        spacing: 16,
        children: [
          for (final level in RainLevel.values)
            Row(
              mainAxisSize: .min,
              children: [
                SizedBox.square(
                  dimension: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: .circular(2),
                      color: levelColor(level, colors),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(levelName(level), style: style),
              ],
            ),
        ],
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.error, required this.onRetry});

  final Object error;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final settings = switch (error) {
      LocationOff() => openLocationSettings,
      LocationRefused(forever: true) => openAppSettings,
      _ => null,
    };
    return Column(
      crossAxisAlignment: .start,
      children: [
        Text(problem(error), style: TextTheme.of(context).titleMedium),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            if (settings != null)
              FilledButton(
                onPressed: () => unawaited(settings()),
                child: const Text('Open settings'),
              ),
            if (error is! MissingToken)
              FilledButton.tonal(
                onPressed: onRetry,
                child: const Text('Try again'),
              ),
          ],
        ),
      ],
    );
  }
}

class _RainScreenState extends ConsumerState<RainScreen> {
  late final AppLifecycleListener _lifecycle;

  Timer? _refresh;

  Timer? _tick;

  @override
  Widget build(BuildContext context) {
    final rain = ref.watch(rainProvider);
    final now = ref.watch(clockProvider)();
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _pull,
          child: ListView(
            padding: const .fromLTRB(24, 16, 24, 24),
            children: [
              // Without a forecast or a problem, _Searching shows the wait.
              if (rain.isLoading && (rain.hasValue || rain.hasError))
                const LinearProgressIndicator(),
              // Above the old forecast: the user must know it is not new.
              if (rain.error case final error?) ...[
                _Problem(error: error, onRetry: _reload),
                if (rain.hasValue) const SizedBox(height: 32),
              ],
              if (rain.value case final forecast?)
                _Forecast(forecast: forecast, now: now),
              if (!rain.hasValue && !rain.hasError) const _Searching(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _stopTimers();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Not onResume: a dialog of Android, as the permission, also resumes.
    _lifecycle = AppLifecycleListener(onHide: _stopTimers, onShow: _show);
    _startTimers();
  }

  Future<void> _pull() async {
    _reload();
    // The screen shows the error: the indicator only waits.
    await ref.read(rainProvider.future).then<void>((_) {}, onError: (_) {});
  }

  // The phone can move: a new forecast also needs a new place.
  void _reload() => ref.invalidate(placeProvider);

  void _show() {
    _reload();
    _startTimers();
  }

  void _startTimers() {
    _stopTimers();
    _refresh = Timer.periodic(refreshPeriod, (_) => _reload());
    // The minutes of the headline change while the forecast stays.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  void _stopTimers() {
    _refresh?.cancel();
    _tick?.cancel();
  }
}

class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: .only(top: 120),
    child: Column(
      children: [
        CircularProgressIndicator(),
        SizedBox(height: 16),
        Text('Looking for the rain where you are'),
      ],
    ),
  );
}
