import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show AppLifecycleState, LinearProgressIndicator, Widget;
import 'package:meteok/main.dart';
import 'package:meteok/src/place.dart';
import 'package:meteok/src/providers.dart';
import 'package:meteok/src/ui/rain_screen.dart';
import 'package:meteok/src/ui/rain_words.dart';

import 'forecasts.dart';

void main() {
  final now = firstStep.add(const Duration(minutes: 2));

  Widget app({
    int available = 1,
    List<int> levels = const [1, 1, 3, 3, 2, 1, 1, 1, 1],
    Future<Place> Function()? place,
    String token = 'a-token',
  }) => ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(() => now),
      httpClientProvider.overrideWithValue(
        MockClient(
          (_) async => http.Response(
            jsonEncode(rainJson(levels, available: available)),
            200,
          ),
        ),
      ),
      meteoFranceTokenProvider.overrideWithValue(token),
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
    expect(find.text('Moderate rain for 15 min, then dry'), findsOneWidget);
    expect(find.text('Paris 4e'), findsOneWidget);
    final timeline = tester.widget<RainTimeline>(find.byType(RainTimeline));
    expect(timeline.steps, hasLength(9));
    expect(find.text(flaggedNote), findsNothing);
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
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    second.complete((latitude: 48.86, longitude: 2.35));
    await tester.pumpAndSettle();
    expect(find.text('Rain in 8 min'), findsOneWidget);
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
    expect(find.text('No rain'), findsOneWidget);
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

  testWidgets('a build without a token: no button that cannot help', (
    tester,
  ) async {
    await tester.pumpWidget(app(token: ''));
    await tester.pumpAndSettle();
    expect(find.textContaining('no Météo-France token'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });
}
