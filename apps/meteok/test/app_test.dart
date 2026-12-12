import 'dart:async';
import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show
        AppBar,
        AppLifecycleState,
        Brightness,
        ColorFiltered,
        Image,
        Material,
        MaterialApp,
        NavigationBar,
        Offset,
        Scaffold,
        ScrollableState,
        Scrollable,
        Size,
        SizedBox,
        TextButton,
        TextField,
        Tooltip,
        Widget;
import 'package:meteok/main.dart';
import 'package:meteok/src/keys.dart';
import 'package:meteok/src/place.dart';
import 'package:meteok/src/providers.dart';
import 'package:meteok/src/rain/rain_forecast.dart';
import 'package:meteok/src/ui/app_logo.dart';
import 'package:meteok/src/ui/day_view.dart';
import 'package:meteok/src/ui/rain_icons.dart';
import 'package:meteok/src/ui/rain_map.dart';
import 'package:meteok/src/ui/rain_screen.dart';
import 'package:meteok/src/ui/rain_words.dart';
import 'package:meteok/src/ui/settings_screen.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_ui/app_theme.dart';
import 'package:shared_ui/layout.dart';
import 'package:shared_ui/spinning_refresh.dart';

import 'blank_tiles.dart';
import 'forecasts.dart';

void main() {
  final now = firstStep.add(const Duration(minutes: 2));

  /// The time of the step that the map shows.
  Finder mapTime(DateTime step) => find.descendant(
    of: find.byType(RainFrames),
    matching: find.text(clock(step)),
  );

  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  /// Reads the forecast, then the images of the map. No time passes: the map
  /// shows its first step.
  Future<void> pumpMap(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  /// The logo in its disc, at the top of the screen: a reading runs.
  final loader = find.descendant(
    of: find.byType(SpinningRefresh),
    matching: find.byType(AppLogo),
  );

  /// With [keys], the key of the portal comes from them, as in the app.
  Widget app({
    int available = 1,
    http.Response Function()? hours,
    MeteoFranceKeys? keys,
    List<int> levels = const [1, 1, 3, 3, 2, 1, 1, 1, 1],
    http.Response Function(http.Request) map = blankRain,
    Future<Place> Function()? place,
    String portalKey = '',
    String token = 'a-token',
  }) => ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(() => now),
      httpClientProvider.overrideWithValue(
        MockClient(
          (request) async => switch (request.url.path) {
            '/v2/forecast' => hours!(),
            '/v3/rain' => http.Response(
              jsonEncode(rainJson(levels, available: available)),
              200,
            ),
            _ => map(request),
          },
        ),
      ),
      mapTilesProvider.overrideWithValue(BlankTiles()),
      keysProvider.overrideWithValue(keys ?? MeteoFranceKeys()),
      meteoFranceTokenProvider.overrideWithValue(token),
      if (keys == null) portalKeyProvider.overrideWithValue(portalKey),
      placeProvider.overrideWith(
        (ref) =>
            place?.call() ?? Future.value((latitude: 48.86, longitude: 2.35)),
      ),
    ],
    retry: noRetry,
    child: const MeteokApp(),
  );

  testWidgets('the rain of the next hour: a sentence and a graph', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
    expect(
      find.text(
        '${clock(stepStart(2))} to ${clock(stepStart(5))}, moderate rain',
      ),
      findsOneWidget,
    );
    expect(find.text('Paris 4e'), findsOneWidget);
    final timeline = tester.widget<RainTimeline>(find.byType(RainTimeline));
    expect(timeline.steps, hasLength(9));
    expect(find.text(flaggedNote), findsNothing);
  });

  testWidgets('the design of the two apps: the theme, the bars, the tooltips', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final root = tester.widget<MaterialApp>(find.byType(MaterialApp));
    for (final (theme, brightness) in [
      (root.theme!, Brightness.light),
      (root.darkTheme!, Brightness.dark),
    ]) {
      expect(theme, appTheme(brightness: brightness, seed: AppLogo.color));
    }
    expect(tester.getSize(find.byType(NavigationBar)).height, bottomBarHeight);

    final view = find
        .ancestor(matching: find.byType(Tooltip), of: find.text('Today'))
        .last;
    final center = tester.getCenter(view);
    await tester.longPress(view);
    await tester.pumpAndSettle();
    // The label, then the tooltip above it.
    final words = find.text('Today');
    expect(words, findsNWidgets(2));
    final above = center.dy - tooltips.verticalOffset!;
    expect(
      tester.getBottomLeft(words.last).dy,
      inInclusiveRange(above - 8, above),
    );
  });

  testWidgets('the bar at the bottom: now, today and tomorrow', (tester) async {
    final local = now.toLocal();
    DateTime at(int day, int hour) =>
        DateTime(local.year, local.month, local.day + day, hour);
    final tomorrow = at(1, 0);
    // The hours from the midnight of today to the one after tomorrow.
    final rain = List<num>.filled(48, 0);
    rain[24 + 8] = 0.3;
    rain[24 + 9] = 3;
    rain[24 + 15] = 0.1;
    await tester.pumpWidget(
      app(
        hours: () => http.Response(
          jsonEncode(
            hoursJson(
              rain,
              days: {
                '${tomorrow.year}-${tomorrow.month}-${tomorrow.day}': (2.6, 9),
              },
              start: at(0, 0),
            ),
          ),
          200,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DayView), findsNothing);

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('No rain until midnight'), findsOneWidget);
    expect(find.byType(RainTimeline), findsNothing);
    expect(find.byType(RainMap), findsNothing);

    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();
    expect(find.text('Rain tomorrow'), findsOneWidget);
    expect(find.text('08:00 to 10:00, moderate rain'), findsOneWidget);
    expect(find.text('15:00 to 16:00, light rain'), findsOneWidget);
    expect(find.text('3° / 9°'), findsOneWidget);
    expect(find.text('12:00'), findsOneWidget);

    await tester.tap(find.text('Now'));
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
    expect(find.byType(RainMap), findsOneWidget);
  });

  testWidgets('a day that fails: its problem, and the next hour stays', (
    tester,
  ) async {
    var fails = true;
    final start = DateTime(now.toLocal().year, 12, now.toLocal().day);
    await tester.pumpWidget(
      app(
        hours: () => fails
            ? http.Response('', 500)
            : http.Response(
                jsonEncode(hoursJson(List.filled(48, 0), start: start)),
                200,
              ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Can't get the forecast"), findsOneWidget);
    fails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No rain tomorrow'), findsOneWidget);
    await tester.tap(find.text('Now'));
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
  });

  testWidgets('two showers in the hour: a line for each one', (tester) async {
    await tester.pumpWidget(app(levels: const [4, 2, 1, 1, 1, 1, 2, 1, 1]));
    await tester.pumpAndSettle();
    expect(find.text('Rain stops in 8 min'), findsOneWidget);
    String period(int start, int end) =>
        '${clock(stepStart(start))} to ${clock(stepStart(end))}';
    expect(find.text('${period(0, 2)}, heavy rain'), findsOneWidget);
    expect(find.text('${period(6, 7)}, light rain'), findsOneWidget);
  });

  testWidgets('a place flagged by Météo-France: the forecast and a note', (
    tester,
  ) async {
    await tester.pumpWidget(app(available: 0));
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
    expect(find.text(flaggedNote), findsOneWidget);
  });

  testWidgets('the graph has a text for a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('^From .*moderate rain until')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a new reading fails: the problem above the old forecast', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      app(
        place: () async {
          calls++;
          if (calls > 1) throw const LocationOff();
          return (latitude: 48.86, longitude: 2.35);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(refreshPeriod);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.textContaining('location of the phone is off'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Rain in 8 min'), findsOneWidget);
  });

  testWidgets('the reading of each 5 minutes: the loader, over the forecast', (
    tester,
  ) async {
    var calls = 0;
    final second = Completer<Place>();
    await tester.pumpWidget(
      app(
        place: () {
          calls++;
          return calls == 1
              ? Future.value((latitude: 48.86, longitude: 2.35))
              : second.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(loader, findsNothing);
    await tester.pump(refreshPeriod);
    await tester.pump(const Duration(milliseconds: 100));
    expect(loader, findsOneWidget);
    expect(find.text('Rain in 8 min'), findsOneWidget);
    second.complete((latitude: 48.86, longitude: 2.35));
    await tester.pumpAndSettle();
    expect(loader, findsNothing);
  });

  testWidgets('try again after a problem: the wait shows', (tester) async {
    var calls = 0;
    final second = Completer<Place>();
    await tester.pumpWidget(
      app(
        place: () {
          calls++;
          if (calls == 1) return Future.error(const NoPosition());
          return second.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(loader, findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(loader, findsOneWidget);
    expect(find.bySemanticsLabel('Updating'), findsOneWidget);
    second.complete((latitude: 48.86, longitude: 2.35));
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
    expect(loader, findsNothing);
  });

  testWidgets('the first wait: the logo comes down in a disc', (tester) async {
    final place = Completer<Place>();
    await tester.pumpWidget(app(place: () => place.future));
    await tester.pump(const Duration(milliseconds: 100));
    final top = tester.getTopLeft(loader).dy;
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(loader).dy, greaterThan(top));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(loader), const Size.square(SpinningRefresh.size));
    final logo = find.descendant(
      of: find.byType(AppBar),
      matching: find.byType(AppLogo),
    );
    expect(logo, findsOneWidget);
    expect(tester.getCenter(logo).dx, lessThan(56));
    expect(find.bySemanticsLabel('Meteok'), findsWidgets);
    place.complete((latitude: 48.86, longitude: 2.35));
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
    expect(loader, findsNothing);
  });

  testWidgets('a pull: the same logo in a disc, until the reading ends', (
    tester,
  ) async {
    var calls = 0;
    final second = Completer<Place>();
    await tester.pumpWidget(
      app(
        place: () {
          calls++;
          return calls == 1
              ? Future.value((latitude: 48.86, longitude: 2.35))
              : second.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(find.text('Rain in 8 min'), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(loader, findsOneWidget);
    expect(tester.getSize(loader), const Size.square(SpinningRefresh.size));
    final disc = tester.widget<Material>(
      find.ancestor(of: loader, matching: find.byType(Material)).first,
    );
    expect(disc.color, AppLogo.color);
    expect(calls, 2);
    second.complete((latitude: 48.86, longitude: 2.35));
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
    expect(loader, findsNothing);
  });

  testWidgets('a dialog of Android does not read the place again', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      app(
        place: () async {
          calls++;
          return (latitude: 48.86, longitude: 2.35);
        },
      ),
    );
    await tester.pumpAndSettle();
    final binding = tester.binding;
    // The permission dialog or the notification shade: inactive, then back.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls, 1);
    // Back from the background: a new reading.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('in the background, the timers do not read the place', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      app(
        place: () async {
          calls++;
          return (latitude: 48.86, longitude: 2.35);
        },
      ),
    );
    await tester.pumpAndSettle();
    final binding = tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(refreshPeriod * 3);
    expect(calls, 1);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('no rain at all: the dry sentence', (tester) async {
    await tester.pumpWidget(app(levels: List.filled(9, 1)));
    await tester.pumpAndSettle();
    expect(find.text('No rain for 58 min'), findsOneWidget);
    // No line under it: the headline tells all.
    expect(find.textContaining(RegExp(r'\d to \d')), findsNothing);
    expect(find.byType(LevelIcon), findsNWidgets(RainLevel.values.length));
    expect(
      find.bySemanticsLabel(
        // One node: the headline, then its time.
        RegExp('No rain for 58 min\nuntil ${clock(stepStart(9))}'),
      ),
      findsOneWidget,
    );
    expect(find.text(clock(stepStart(9))), findsWidgets);
  });

  testWidgets('the permission refused for ever: the settings of the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(place: () => Future.error(const LocationRefused(forever: true))),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('needs your location'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('try again asks for the place again', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      app(
        place: () async {
          calls++;
          if (calls == 1) throw const LocationOff();
          return (latitude: 48.86, longitude: 2.35);
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('location of the phone is off'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Rain in 8 min'), findsOneWidget);
  });

  testWidgets('the API key: entered in the settings, the rain on the map', (
    tester,
  ) async {
    final keys = MeteoFranceKeys();
    await tester.pumpWidget(app(keys: keys));
    await tester.pumpAndSettle();
    expect(find.byType(RainFrames), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Not set: no rain map'), findsOneWidget);
    await tester.tap(find.text(keyTitle(MeteoFranceKey.portal)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' a-key ');
    // Save turns on with the text.
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(keys[MeteoFranceKey.portal], 'a-key');
    expect(find.text('Set: the rain map'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(RainFrames), findsOneWidget);
  });

  testWidgets('the map: under the graph, on the place, fixed', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final map = tester.widget<RainMap>(find.byType(RainMap));
    expect(map.place, (latitude: 48.86, longitude: 2.35));
    expect(
      tester.getTopLeft(find.byType(RainMap)).dy,
      greaterThan(tester.getBottomLeft(find.byType(RainTimeline)).dy),
    );
    final options = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
    expect(options.interactionOptions.flags, InteractiveFlag.none);
  });

  testWidgets('a refused token: try again, no settings', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          httpClientProvider.overrideWithValue(
            MockClient((_) async => http.Response('', 401)),
          ),
          keysProvider.overrideWithValue(MeteoFranceKeys()),
          mapTilesProvider.overrideWithValue(BlankTiles()),
          meteoFranceTokenProvider.overrideWithValue('an-old-token'),
          placeProvider.overrideWith(
            (ref) => Future.value((latitude: 48.86, longitude: 2.35)),
          ),
        ],
        retry: noRetry,
        child: const MeteokApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('refused the request'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    // The user cannot change the token.
    expect(find.text('Open settings'), findsNothing);
  });

  testWidgets('the logo opens the settings', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Not set: no rain map'), findsOneWidget);
  });

  testWidgets('no API key: no rain on the map, and a way to the settings', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byType(RainFrames), findsNothing);
    expect(find.textContaining('Enter the Météo-France API key'), findsOne);
    final settings = find.widgetWithText(TextButton, 'Settings');
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('the rain of the next hour, one step after the other', (
    tester,
  ) async {
    final asked = <http.Request>[];
    await tester.pumpWidget(
      app(
        map: (request) {
          asked.add(request);
          return blankRain(request);
        },
        portalKey: 'a-key',
      ),
    );
    await pumpMap(tester);
    final steps = [
      for (var i = 0; i <= 4; i++) firstStep.add(Duration(minutes: 15 * i)),
    ];
    expect(asked.map((ask) => ask.headers['apikey']).toSet(), {'a-key'});
    expect(asked.map((ask) => ask.url.queryParameters['time']).toSet(), {
      for (final step in steps) '${step.toIso8601String().substring(0, 19)}Z',
    });
    expect(asked.any((ask) => ask.url.toString().contains('a-key')), isFalse);
    expect(mapTime(steps[0]), findsOneWidget);
    await tester.pump(RainFrames.stepTime);
    expect(mapTime(steps[1]), findsOneWidget);
    await tester.pump(RainFrames.stepTime * 4);
    expect(mapTime(steps[0]), findsOneWidget);
  });

  testWidgets('no animations: the rain of now only', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(app(portalKey: 'a-key'));
    await tester.pumpAndSettle();
    expect(mapTime(firstStep), findsOneWidget);
    await tester.pump(RainFrames.stepTime * 2);
    expect(mapTime(firstStep), findsOneWidget);
  });

  testWidgets('a refused API key: a message and a way to the settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(map: (_) => http.Response('', 401), portalKey: 'an-old-key'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RainFrames), findsNothing);
    expect(find.textContaining('refused the API key'), findsOneWidget);
    final settings = find.widgetWithText(TextButton, 'Settings');
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('in the background, the rain map does not change', (
    tester,
  ) async {
    await tester.pumpWidget(app(portalKey: 'a-key'));
    await pumpMap(tester);
    final binding = tester.binding;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(RainFrames.stepTime * 3);
    expect(mapTime(firstStep), findsOneWidget);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(RainFrames.stepTime);
    expect(mapTime(firstStep.add(const Duration(minutes: 15))), findsOneWidget);
  });

  testWidgets('under the settings, the rain map does not change', (
    tester,
  ) async {
    await tester.pumpWidget(app(portalKey: 'a-key'));
    await pumpMap(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.pump(RainFrames.stepTime * 3);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(mapTime(firstStep), findsOneWidget);
  });

  testWidgets('heavy rain: the three drops fit under the headline', (
    tester,
  ) async {
    await tester.pumpWidget(app(levels: List.filled(9, 4)));
    await tester.pumpAndSettle();
    expect(
      find.text('From ${clock(stepStart(0))}, heavy rain'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the phone moves: the map follows it', (tester) async {
    var place = (latitude: 48.86, longitude: 2.35);
    await tester.pumpWidget(app(place: () async => place));
    await tester.pumpAndSettle();
    place = (latitude: 45.76, longitude: 4.84);
    await tester.pump(refreshPeriod);
    await tester.pumpAndSettle();
    final camera = MapCamera.of(tester.element(find.byType(TileLayer)));
    expect(camera.center.latitude, closeTo(45.76, 0.01));
    expect(camera.center.longitude, closeTo(4.84, 0.01));
  });

  testWidgets('a new reading loads the rain again, and an error keeps it', (
    tester,
  ) async {
    var images = 0;
    var works = true;
    await tester.pumpWidget(
      app(
        map: (request) {
          // Not the check of the key: 1 pixel.
          if (request.url.queryParameters['width'] != '1') images++;
          return works ? blankRain(request) : http.Response('', 500);
        },
        portalKey: 'a-key',
      ),
    );
    await pumpMap(tester);
    await tester.pump(RainFrames.stepTime * 2);
    expect(images, 5);
    works = false;
    await tester.pump(refreshPeriod);
    await pumpMap(tester);
    expect(images, 10);
    expect(find.byType(RainFrames), findsOneWidget);
  });

  testWidgets('a map that comes back does not load the rain again', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 200);
    addTearDown(tester.view.reset);
    var images = 0;
    await tester.pumpWidget(
      app(
        map: (request) {
          if (request.url.queryParameters['width'] != '1') images++;
          return blankRain(request);
        },
        portalKey: 'a-key',
      ),
    );
    await pumpMap(tester);
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    Future<void> scrollTo(double pixels) async {
      list.position.jumpTo(pixels);
      await pumpMap(tester);
    }

    await scrollTo(500);
    expect(find.byType(RainFrames), findsOneWidget);
    await scrollTo(0);
    expect(find.byType(RainFrames), findsNothing);
    await scrollTo(500);
    expect(find.byType(RainFrames), findsOneWidget);
    expect(images, 5);
  });

  testWidgets('a map with no width does not fail', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          httpClientProvider.overrideWithValue(
            MockClient((request) async => blankRain(request)),
          ),
          mapTilesProvider.overrideWithValue(BlankTiles()),
          portalKeyProvider.overrideWithValue('a-key'),
        ],
        retry: noRetry,
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 0, child: RainMap(place: bordeaux)),
          ),
        ),
      ),
    );
    await pumpMap(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a step with no image is not in the loop', (tester) async {
    final missing = firstStep.add(const Duration(minutes: 15));
    await tester.pumpWidget(
      app(
        map: (request) =>
            request.url.queryParameters['time'] ==
                '${missing.toIso8601String().substring(0, 19)}Z'
            ? http.Response('', 500)
            : blankRain(request),
        portalKey: 'a-key',
      ),
    );
    await pumpMap(tester);
    expect(mapTime(firstStep), findsOneWidget);
    await tester.pump(RainFrames.stepTime);
    expect(mapTime(missing), findsNothing);
    expect(mapTime(firstStep.add(const Duration(minutes: 30))), findsOneWidget);
    expect(find.textContaining('not available'), findsNothing);
  });

  testWidgets('no image at all: a line under the map, not dry weather', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(map: (_) => http.Response('', 500), portalKey: 'a-key'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RainFrames), findsNothing);
    expect(find.textContaining('not available now'), findsOneWidget);
  });

  testWidgets('dark mode: the colors of the map do not change', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byType(TileLayer), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(TileLayer),
        matching: find.byType(ColorFiltered),
      ),
      findsNothing,
    );
  });

  testWidgets('the sources are in the settings, not on the map', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.textContaining('IGN'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plan IGN'), findsOneWidget);
    expect(find.textContaining('Rain: Météo-France'), findsOneWidget);
  });

  testWidgets('a new key with no network: not refused', (tester) async {
    final keys = MeteoFranceKeys();
    await keys.save(MeteoFranceKey.portal, 'an-old-key');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          httpClientProvider.overrideWithValue(
            MockClient((request) async {
              if (request.headers['apikey'] == 'an-old-key') {
                return http.Response('', 401);
              }
              throw http.ClientException('No network');
            }),
          ),
          keysProvider.overrideWithValue(keys),
          mapTilesProvider.overrideWithValue(BlankTiles()),
        ],
        retry: noRetry,
        child: const MaterialApp(
          home: Scaffold(body: RainMap(place: bordeaux)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('refused the API key'), findsOneWidget);
    await keys.save(MeteoFranceKey.portal, 'a-new-key');
    await tester.pumpAndSettle();
    // The new tries of the client.
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('refused the API key'), findsNothing);
  });

  testWidgets('the key field keeps only what a header accepts', (tester) async {
    final keys = MeteoFranceKeys();
    await tester.pumpWidget(
      MaterialApp(
        home: KeyDialog(keyName: MeteoFranceKey.portal, keys: keys),
      ),
    );
    await tester.enterText(find.byType(TextField), 'a-\u200bkey\u00e9 ');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(keys[MeteoFranceKey.portal], 'a-key');
  });

  testWidgets('the rain covers the map exactly', (tester) async {
    await tester.pumpWidget(app(portalKey: 'a-key'));
    await pumpMap(tester);
    final rain = find.descendant(
      of: find.byType(RainFrames),
      matching: find.byType(Image),
    );
    expect(tester.getRect(rain), tester.getRect(find.byType(FlutterMap)));
  });
}
