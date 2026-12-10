import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/data/episode_source.dart';
import 'package:podkast/src/library/trending_store.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/providers/feeds.dart';
import 'package:podkast/src/providers/provider_scope.dart';
import 'package:podkast/src/providers/services.dart';

import '../support/fakes.dart';

void main() {
  late Completer<void> gate;
  late ProviderContainer container;

  setUp(() {
    gate = Completer<void>();
    container = ProviderContainer(
      overrides: [
        episodeSourceProvider(dartPodcast.feedUrl)
            .overrideWithValue(_SlowSource(gate)),
        trendingProvider.overrideWithValue(_SlowTrending(gate)),
      ],
      retry: noRetry,
    );
  });
  tearDown(() => container.dispose());

  // The page closes while the refresh runs: the provider is disposed.
  test(
    'a podcast refresh that ends after its page closes does not throw',
    () async {
      final page = container.listen(
        feedRefreshProvider(dartPodcast),
        (_, _) {},
      );
      final refreshing = container
          .read(feedRefreshProvider(dartPodcast).notifier)
          .refresh();
      page.close();
      await container.pump();

      gate.complete();
      await expectLater(refreshing, completes);
    },
  );

  test(
    'a Trending refresh that ends after its page closes does not throw',
    () async {
      final page = container.listen(trendingRefreshProvider, (_, _) {});
      final refreshing = container
          .read(trendingRefreshProvider.notifier)
          .refresh();
      page.close();
      await container.pump();

      gate.complete();
      await expectLater(refreshing, completes);
    },
  );

  test('a refresh that ends while its page is open gives its result', () async {
    final seen = <AsyncValue<void>?>[];
    container.listen(
      feedRefreshProvider(dartPodcast),
      (_, next) => seen.add(next),
    );
    final refreshing = container
        .read(feedRefreshProvider(dartPodcast).notifier)
        .refresh();
    gate.complete();
    await refreshing;
    expect(seen, [isA<AsyncLoading<void>>(), isA<AsyncData<void>>()]);
  });
}

/// Each refresh waits for [gate].
class _SlowSource implements EpisodeSource {
  _SlowSource(this.gate);

  final Completer<void> gate;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> refresh(Podcast podcast, {bool force = false}) => gate.future;
}

/// Each refresh waits for [gate].
class _SlowTrending implements TrendingStore {
  _SlowTrending(this.gate);

  final Completer<void> gate;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> refresh({bool force = false}) => gate.future;
}
