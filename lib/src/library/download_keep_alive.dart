/// Downloads that go on with the screen off: see [DownloadKeepAlive].
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Keeps the app able to download while downloads run.
///
/// Android 15 cuts the network of an app in the background (screen off,
/// another app in front) unless a foreground service runs. Playback has
/// its own; downloads get one too, while any is running or waiting.
abstract interface class DownloadKeepAlive {
  /// [count] downloads run or wait: start, or update, the service.
  Future<void> hold(int count);

  /// No download left: stop the service.
  Future<void> release();
}

/// Android: `DownloadService`, a `dataSync` foreground service with a
/// notification ("Downloading 3 episodes"), through `MainActivity`.
///
/// From Android 13, the notification shows only with the notification
/// permission: the first download asks for it, one time for each start of
/// the app. Without it, the downloads go on, with no notification. See
/// spec/notifications.md.
class AndroidDownloadKeepAlive implements DownloadKeepAlive {
  const AndroidDownloadKeepAlive();

  static const _channel = MethodChannel('podkast/downloads');
  static var _permissionAsked = false;

  @override
  Future<void> hold(int count) {
    if (!_permissionAsked) {
      _permissionAsked = true;
      // Not awaited: the downloads do not wait for the answer.
      unawaited(Permission.notification.request());
    }
    return _call('hold', {'count': count});
  }

  @override
  Future<void> release() => _call('release');

  /// A refused service (Android can refuse it from the background) leaves
  /// the downloads as they were: they run while the app is in front.
  Future<void> _call(String method, [Map<String, Object?>? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (e) {
      debugPrint('Download service: $method refused: ${e.message}');
    }
  }
}

/// Linux and tests: an app in the background keeps its network.
class NoDownloadKeepAlive implements DownloadKeepAlive {
  const NoDownloadKeepAlive();

  @override
  Future<void> hold(int count) async {}

  @override
  Future<void> release() async {}
}
