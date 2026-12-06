/// The next queued episode, fetched before its turn: see [NextPreloader].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/http_client.dart';
import '../data/podcast_index_client.dart' show PodcastIndexClient;
import 'listening_history.dart';
import 'playback.dart';

/// Fetches the next queued episode before its turn, so the queue goes on
/// without network. Keeps two files: the current and the next.
class NextPreloader {
  NextPreloader({required this.directory, http.Client? httpClient})
    : _http = httpClient ?? newHttpClient();

  /// Episodes whose fetch failed: streamed, not fetched again.
  final _failed = <NowPlaying>{};

  final String directory;
  Future<void>? _fetch;

  /// The episode being fetched, and its end.
  NowPlaying? _fetching;

  final http.Client _http;

  /// Stops the fetch of [_fetching] at once: closes its connection.
  void Function()? _stop;

  /// The episode being fetched, if any.
  NowPlaying? get fetching => _fetching;

  /// The fetch in progress, if any: tests wait for it.
  @visibleForTesting
  Future<void>? get pending => _fetch;

  /// Stops the fetch in progress (the queue changed): its file is not
  /// kept, and it can be fetched again later.
  void cancel() {
    _fetching = null;
    _stopFetch();
  }

  /// The fetched file of [item], when whole.
  Uri? fileFor(NowPlaying item) {
    final file = File(_pathOf(item));
    return file.existsSync() ? file.uri : null;
  }

  /// Fetches [next], unless done, on its way, or failed. Deletes the files of
  /// other episodes than [next] and [keep].
  void prepare(NowPlaying next, {NowPlaying? keep}) {
    if (next == _fetching || _failed.contains(next)) return;
    if (fileFor(next) != null) return;
    cancel();
    _fetching = next;
    _fetch = _fetchFile(next, keep: keep);
  }

  /// Deletes [file], which another fetch may have deleted first.
  Future<void> _deleteIfThere(File file) async {
    try {
      await file.delete();
    } on PathNotFoundException {
      // Already gone.
    }
  }

  /// Deletes every file but [keepPaths], with `.part` files of cut fetches. An
  /// older fetch still running then fails to rename, and is not kept.
  Future<void> _deleteOthers({required Set<String> keepPaths}) async {
    final folder = Directory(directory);
    if (!folder.existsSync()) return;
    await for (final entry in folder.list()) {
      if (entry is! File || keepPaths.contains(entry.path)) continue;
      await _deleteIfThere(entry);
    }
  }

  Future<void> _fetchFile(NowPlaying next, {NowPlaying? keep}) async {
    final path = _pathOf(next);
    final part = File('$path.part');
    try {
      await _deleteOthers(keepPaths: {path, if (keep != null) _pathOf(keep)});
      await part.parent.create(recursive: true);
      final request = http.Request('GET', next.episode.audioUrl)
        ..headers['User-Agent'] = PodcastIndexClient.userAgent;
      final response = await _http.send(request);
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final sink = part.openWrite();
      final done = Completer<void>();
      final body = response
          .limitedTo(maxAudioBytes)
          .listen(
            sink.add,
            cancelOnError: true,
            onDone: done.complete,
            onError: done.completeError,
          );
      // Cancelled while connecting.
      if (_fetching != next) {
        await body.cancel();
        return await sink.close();
      }
      _stop = () {
        unawaited(body.cancel());
        if (!done.isCompleted) done.complete();
      };
      try {
        await done.future;
      } finally {
        await sink.close();
      }
      // Cancelled, or another episode asked for: this one is not needed.
      if (_fetching != next) return;
      await part.rename(path);
    } on Exception catch (e) {
      // Streamed then, as without the preloader.
      debugPrint('Next episode not fetched: $e');
      if (_fetching == next) _failed.add(next);
    } finally {
      await _deleteIfThere(part);
      if (_fetching == next) {
        _fetching = null;
        _stop = null;
      }
    }
  }

  /// One name per episode; the audio extension is kept for the players.
  String _pathOf(NowPlaying item) {
    final key = ListeningHistory.keyFor(item.podcast, item.episode);
    final hash = sha1.convert(utf8.encode(key)).toString();
    final segment = item.episode.audioUrl.pathSegments.lastOrNull ?? '';
    final match = RegExp(r'\.([A-Za-z0-9]{2,4})$').firstMatch(segment);
    return '$directory/$hash.${match?.group(1)?.toLowerCase() ?? 'mp3'}';
  }

  /// Stops the fetch in progress, if any.
  void _stopFetch() {
    final stop = _stop;
    _stop = null;
    stop?.call();
  }
}
