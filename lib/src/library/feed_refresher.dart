/// Keeps subscriptions fresh while the app is used: see [FeedRefresher].
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'feed_repository.dart';
import 'subscriptions.dart';

/// Refreshes the subscriptions older than [FeedRepository.startMaxAge] when
/// the app starts and each time it comes back to the foreground. Never in
/// the background. One run at a time: a resume during a run is skipped.
class FeedRefresher {
  FeedRefresher({required this._feeds, required this._subscriptions});

  final FeedRepository _feeds;
  final SubscriptionStore _subscriptions;
  AppLifecycleListener? _lifecycle;
  Future<void>? _running;

  /// Refreshes now, then on every return to the foreground.
  void start() {
    _lifecycle ??= AppLifecycleListener(onResume: refreshNow);
    refreshNow();
  }

  /// The run in progress, or a new one.
  Future<void> refreshNow() => _running ??= _feeds
      .refreshStale(_subscriptions.podcasts)
      .whenComplete(() {
        _running = null;
      });

  void dispose() {
    _lifecycle?.dispose();
    _lifecycle = null;
  }
}
