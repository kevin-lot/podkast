/// The one screen of the app: the rain of the next hour where the phone is.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_ui/spinning_refresh.dart';

import '../place.dart';
import '../providers.dart';
import '../rain/rain_forecast.dart';
import 'app_logo.dart';
import 'rain_icons.dart';
import 'rain_map.dart';
import 'rain_words.dart';
import 'settings_screen.dart';

/// How often the forecast is read again while the screen is open: the
/// radar of Météo-France changes each 5 minutes.
const refreshPeriod = Duration(minutes: 5);

/// The height of a bar of heavy rain.
const _barHeight = 120.0;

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
    final level = summaryLevel(summary);
    final time = headlineTime(summary);
    final more = detail(summary);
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
              summaryIcon(summary),
              color: level.isWet ? levelColor(level, colors) : colors.primary,
              size: 32,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(headline(summary, now), style: text.headlineMedium),
            ),
            if (time != null) ...[
              const SizedBox(width: 8),
              TimeChip(summary: summary, time: time),
            ],
          ],
        ),
        if (more != null) ...[
          const SizedBox(height: 8),
          Row(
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
                  more,
                  style: text.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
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

  /// A pull to refresh shows its own logo that turns.
  var _pulling = false;

  Timer? _refresh;

  Timer? _tick;

  @override
  Widget build(BuildContext context) {
    final rain = ref.watch(rainProvider);
    final now = ref.watch(clockProvider)();
    // Without a forecast or a problem, _Searching shows the wait.
    final updating =
        rain.isLoading && (rain.hasValue || rain.hasError) && !_pulling;
    return Scaffold(
      appBar: AppBar(
        leading: Semantics(
          value: updating ? 'Updating' : null,
          child: IconButton(
            icon: Turning(turning: updating, child: const AppLogo()),
            onPressed: _openSettings,
            // The logo opens the settings, as in Podkast.
            tooltip: 'Settings',
          ),
        ),
        title: const Text('Rain'),
        titleSpacing: 4,
      ),
      body: SafeArea(
        child: SpinningRefresh(
          // The icon fills the disc: its gradient reaches the edge.
          color: AppLogo.color,
          mark: const AppLogo(size: SpinningRefresh.size),
          onRefresh: _pull,
          child: ListView(
            // Pull-to-refresh needs it scrollable even when it fits.
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const .fromLTRB(24, 16, 24, 24),
            children: [
              // Above the old forecast: the user must know it is not new.
              if (rain.error case final error?) ...[
                _Problem(error: error, onRetry: _reload),
                if (rain.hasValue) const SizedBox(height: 32),
              ],
              if (rain.value case final forecast?)
                _Forecast(forecast: forecast, now: now),
              // Under the graph, with the place of the forecast.
              if ((rain.value, ref.watch(placeProvider).value) case (
                _?,
                final place?,
              )) ...[
                const SizedBox(height: 24),
                RainMap(place: place),
              ],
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

  Future<void> _openSettings() =>
      Navigator.of(context).push(SettingsScreen.route());

  Future<void> _pull() async {
    setState(() => _pulling = true);
    _reload();
    // The screen shows the error: the indicator only waits.
    await ref.read(rainProvider.future).then<void>((_) {}, onError: (_) {});
    if (mounted) setState(() => _pulling = false);
  }

  // The phone can move: a new forecast also needs a new place.
  void _reload() {
    ref.invalidate(placeProvider);
    // A key of the portal can expire.
    ref.invalidate(portalKeyRefusedProvider);
    ref.invalidate(rainImageProvider);
  }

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
        Turning(turning: true, child: AppLogo(size: 72)),
        SizedBox(height: 24),
        Text('Looking for the rain where you are'),
      ],
    ),
  );
}
