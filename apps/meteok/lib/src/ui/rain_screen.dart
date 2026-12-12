/// The main screen of the app: the rain where the phone is, in the next hour,
/// today and tomorrow.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_ui/home_bar.dart';
import 'package:shared_ui/layout.dart';
import 'package:shared_ui/spinning_refresh.dart';

import '../place.dart';
import '../providers.dart';
import '../rain/hourly_forecast.dart';
import '../rain/rain_forecast.dart';
import 'app_logo.dart';
import 'day_view.dart';
import 'rain_icons.dart';
import 'rain_map.dart';
import 'rain_parts.dart';
import 'rain_words.dart';
import 'settings_screen.dart';

/// How often the forecast is read again while the screen is open: the
/// radar of Météo-France changes each 5 minutes.
const refreshPeriod = Duration(minutes: 5);

/// The rain now, today or tomorrow: the bar at the bottom changes the view.
class RainScreen extends ConsumerStatefulWidget {
  const RainScreen({super.key});

  @override
  ConsumerState<RainScreen> createState() => _RainScreenState();
}

/// The graph of the next hour: the width of a bar is the length of its step,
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
              height: RainBar.maxHeight,
              child: Row(
                crossAxisAlignment: .end,
                children: [
                  for (final step in steps)
                    Expanded(
                      flex: step.length.inMinutes.clamp(1, 60),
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

/// The views, in the order of the bar at the bottom: from now to later.
enum _View { now, today, tomorrow }

/// A view in the bar at the bottom. [NavigationDestination] puts its tooltip
/// at its own place: this one is at the place of the theme.
class _Destination extends StatelessWidget {
  const _Destination({required this.icon, required this.label});

  final IconData icon;

  final String label;

  @override
  Widget build(BuildContext context) => Tooltip(
    // The label already says it.
    excludeFromSemantics: true,
    message: label,
    child: NavigationDestination(icon: Icon(icon), label: label, tooltip: ''),
  );
}

class _Forecast extends StatelessWidget {
  const _Forecast({required this.forecast, required this.now});

  final RainForecast forecast;

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final summary = forecast.summary(now);
    final level = summaryLevel(summary);
    final time = headlineTime(summary);
    return Column(
      crossAxisAlignment: .start,
      children: [
        PlaceLine(place: forecast.place, updated: forecast.updated),
        const SizedBox(height: 32),
        Headline(
          chip: time == null
              ? null
              : InfoChip(
                  icon: Icons.schedule,
                  text: clock(time),
                  words: headlineTimeWords(summary, time),
                ),
          icon: summaryIcon(summary),
          level: level,
          text: headline(summary, now),
        ),
        RainPeriods(
          rain: forecast.steps.rainAfter(now),
          until: forecast.steps.last.end,
        ),
        const SizedBox(height: 32),
        RainTimeline(now: now, steps: forecast.steps),
        const SizedBox(height: 16),
        const RainLegend(),
        if (forecast.flagged) ...[
          const SizedBox(height: 16),
          Text(
            flaggedNote,
            style: TextTheme.of(context).bodyMedium
                ?.copyWith(color: ColorScheme.of(context).onSurfaceVariant),
          ),
        ],
      ],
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

  var _view = _View.now;

  Timer? _refresh;

  Timer? _tick;

  /// The forecast of the view.
  FutureProvider<Object> get _forecast => switch (_view) {
    _View.now => rainProvider,
    _View.today || _View.tomorrow => hourlyProvider,
  };

  @override
  Widget build(BuildContext context) {
    final forecast = ref.watch(_forecast);
    final now = ref.watch(clockProvider)();
    // Without a forecast or a problem, _Searching shows the wait.
    final updating =
        forecast.isLoading &&
        (forecast.hasValue || forecast.hasError) &&
        !_pulling;
    return Scaffold(
      appBar: homeBar(
        context,
        logo: (size) => Semantics(
          value: updating ? 'Updating' : null,
          child: Turning(
            turning: updating,
            child: AppLogo(size: size),
          ),
        ),
        onSettings: _openSettings,
        title: const Text('Rain'),
      ),
      bottomNavigationBar: NavigationBar(
        destinations: const [
          _Destination(icon: Icons.schedule, label: 'Now'),
          _Destination(icon: Icons.today, label: 'Today'),
          _Destination(icon: Icons.event, label: 'Tomorrow'),
        ],
        onDestinationSelected: (index) =>
            setState(() => _view = _View.values[index]),
        selectedIndex: _view.index,
      ),
      body: SafeArea(
        child: SpinningRefresh(
          // The icon fills the disc: its gradient reaches the edge.
          color: AppLogo.color,
          mark: const AppLogo(size: SpinningRefresh.size),
          onRefresh: _pull,
          child: ListView(
            // Each view starts at its top.
            key: ValueKey(_view),
            // Pull-to-refresh needs it scrollable even when it fits.
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const .fromLTRB(screenMargin, 16, screenMargin, 24),
            children: [
              // Above the old forecast: the user must know it is not new.
              if (forecast.error case final error?) ...[
                _Problem(error: error, onRetry: _reload),
                if (forecast.hasValue) const SizedBox(height: 32),
              ],
              ..._content(forecast.value, now),
              if (!forecast.hasValue && !forecast.hasError) const _Searching(),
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

  List<Widget> _content(Object? forecast, DateTime now) => switch (forecast) {
    final RainForecast forecast => [
      _Forecast(forecast: forecast, now: now),
      // Under the graph, with the place of the forecast.
      if (ref.watch(placeProvider).value case final place?) ...[
        const SizedBox(height: 24),
        RainMap(place: place),
      ],
    ],
    final HourlyForecast forecast => [_day(forecast, now)],
    _ => const [],
  };

  Widget _day(HourlyForecast forecast, DateTime now) {
    final today = now.toLocal();
    final (name, time) = switch (_view) {
      _View.tomorrow => (
        DayName.tomorrow,
        DateTime(today.year, today.month, today.day + 1),
      ),
      _ => (DayName.today, today),
    };
    return DayView(
      day: forecast.day(time),
      name: name,
      now: now,
      place: forecast.place,
      updated: forecast.updated,
    );
  }

  Future<void> _openSettings() =>
      Navigator.of(context).push(SettingsScreen.route());

  Future<void> _pull() async {
    setState(() => _pulling = true);
    _reload();
    // The screen shows the error: the indicator only waits.
    await ref.read(_forecast.future).then<void>((_) {}, onError: (_) {});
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
