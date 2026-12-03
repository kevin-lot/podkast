/// Fetching many files from servers that limit downloads: see
/// [PoliteFetcher].
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/http_client.dart';
import '../data/podcast_index_client.dart' show PodcastIndexClient;

/// Fetches files one after the other, gently with servers that limit
/// downloads (Ausha answers 429, without saying for how long).
///
/// [pause] between two fetches of a [FetchSession]. A busy server (429,
/// 5xx) or a dropped connection is tried again after its `Retry-After`, or
/// else after each of [retryDelays], from the same URL each time (a feed's
/// redirect hands out a fresh link). A server asking to wait more than
/// [maxWait], or still refusing after the last delay, is left for the
/// session: its other files fail at once ([HostLimited]).
class PoliteFetcher {
  PoliteFetcher({
    http.Client? httpClient,
    this.maxWait = const Duration(minutes: 5),
    this.pause = const Duration(seconds: 3),
    this.retryDelays = const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
    ],
  }) : _http = httpClient ?? newHttpClient();

  final http.Client _http;
  final Duration maxWait;
  final Duration pause;
  final List<Duration> retryDelays;

  /// Starts a series of fetches; [onWait] tells when a busy server is
  /// waited for (with when the next try goes), then `null` when it ends.
  FetchSession session({void Function(DateTime? until)? onWait}) =>
      FetchSession._(this, onWait);

  /// A `Retry-After` header: seconds, or an HTTP date.
  @visibleForTesting
  static Duration? retryAfter(String? value, DateTime now) {
    if (value == null) return null;
    if (int.tryParse(value.trim()) case final seconds?) {
      return Duration(seconds: seconds < 0 ? 0 : seconds);
    }
    try {
      final wait = HttpDate.parse(value.trim()).difference(now);
      return wait.isNegative ? Duration.zero : wait;
    } on HttpException {
      return null;
    }
  }

  Future<void> _fetch(Uri url, File to) async {
    // A new request each time: from the feed's URL, the redirect gives a
    // fresh link (signed links, as Ausha's, don't last).
    final request = http.Request('GET', url)
      ..headers['User-Agent'] = PodcastIndexClient.userAgent;
    final response = await _http.send(request);
    final status = response.statusCode;
    if (status == 429 || status >= 500) {
      throw _Busy(
        status,
        'HTTP $status from ${url.host}',
        retryAfter: retryAfter(response.headers['retry-after'], DateTime.now()),
      );
    }
    // Not an IOException: a dropped connection is tried again, a missing
    // file is not.
    if (status != 200) throw FetchRefused(status, url);
    final sink = to.openWrite();
    try {
      await sink.addStream(response.limitedTo(maxAudioBytes));
    } finally {
      await sink.close();
    }
  }
}

/// A series of fetches of a [PoliteFetcher]: it paces them, remembers the
/// servers left, and can be cancelled.
class FetchSession {
  FetchSession._(this._fetcher, this._onWait);

  final PoliteFetcher _fetcher;
  final void Function(DateTime? until)? _onWait;

  /// A fetch went already: the next one waits [PoliteFetcher.pause].
  bool _fetched = false;

  /// Servers that kept refusing (429): not asked again in this session.
  final _leftHosts = <String>{};
  bool _cancelled = false;

  /// Ends a wait early, on cancel.
  Completer<void>? _wake;

  bool get cancelled => _cancelled;

  /// Stops at the next fetch, or at once while waiting: the fetch throws
  /// [FetchCancelled].
  void cancel() {
    _cancelled = true;
    if (_wake case final wake? when !wake.isCompleted) wake.complete();
  }

  /// [url] into [to], trying a busy server again (see [PoliteFetcher]).
  Future<void> fetch(Uri url, File to) async {
    final host = url.host;
    if (_leftHosts.contains(host)) {
      throw HostLimited('$host refused earlier downloads of this save');
    }
    final delays = _fetcher.retryDelays;
    for (var attempt = 0; ; attempt++) {
      try {
        await fetchOnce(url, to);
        return;
      } on _Busy catch (e) {
        final delay =
            e.retryAfter ?? (attempt < delays.length ? delays[attempt] : null);
        if (delay == null ||
            delay > _fetcher.maxWait ||
            attempt >= delays.length) {
          if (e.status != 429) rethrow;
          _leftHosts.add(host);
          throw HostLimited('$host: $e');
        }
        debugPrint('$e: trying again in ${delay.inSeconds} s');
        await _wait(delay);
      }
    }
  }

  /// One fetch, [PoliteFetcher.pause] after the one before, not tried
  /// again.
  Future<void> fetchOnce(Uri url, File to) async {
    if (_fetched) await _wait(_fetcher.pause, quietly: true);
    _fetched = true;
    try {
      await _fetcher._fetch(url, to);
    } on FileSystemException {
      rethrow;
    } on IOException catch (e) {
      throw _Busy(null, '$e');
    } on http.ClientException catch (e) {
      throw _Busy(null, '$e');
    } on TimeoutException catch (e) {
      // A silent server, like a dropped connection: tried again.
      throw _Busy(null, '$e');
    }
  }

  /// Waits [delay], or until cancelled; told to [_onWait] unless [quietly].
  Future<void> _wait(Duration delay, {bool quietly = false}) async {
    if (_cancelled) throw const FetchCancelled();
    if (delay > Duration.zero) {
      final wake = _wake = Completer<void>();
      final timer = Timer(delay, wake.complete);
      if (!quietly) _onWait?.call(DateTime.now().add(delay));
      await wake.future;
      timer.cancel();
      _wake = null;
      if (!quietly) _onWait?.call(null);
    }
    if (_cancelled) throw const FetchCancelled();
  }
}

/// The session was cancelled.
class FetchCancelled implements Exception {
  const FetchCancelled();
}

/// The server answered [status], neither 200 nor busy (a missing file):
/// not tried again.
class FetchRefused implements Exception {
  const FetchRefused(this.status, this.url);

  final int status;
  final Uri url;

  @override
  String toString() => 'HTTP $status from $url';
}

/// A server limiting downloads, given up on for this session: worth trying
/// again later.
class HostLimited implements Exception {
  const HostLimited(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A busy server (429, 5xx) or a dropped connection: worth trying again.
class _Busy implements Exception {
  const _Busy(this.status, this.message, {this.retryAfter});

  final String message;
  final Duration? retryAfter;
  final int? status;

  @override
  String toString() => message;
}
