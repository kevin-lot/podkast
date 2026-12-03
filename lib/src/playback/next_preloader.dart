/// The next queued episode, fetched before its turn: see [NextPreloader].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/podcast_index_client.dart' show PodcastIndexClient;
import 'listening_history.dart';
import 'playback.dart';

/// Fetches the next queued episode into [directory] before the current one
/// ends, so the queue goes on without the network at that moment (a
/// tunnel, the metro). The player plays it from the file ([fileFor]).
///
/// Holds at most two files: the episode in the player and the next one.
/// The others are deleted when a new one is fetched. A file is written to
/// `<name>.part` and renamed once whole.
class NextPreloader {
  NextPreloader({required this.directory, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final String directory;
  final http.Client _http;

  /// The episode being fetched, and its end.
  NowPlaying? _fetching;
  Future<void>? _fetch;

  /// Episodes whose fetch failed: streamed, not fetched again.
  final _failed = <NowPlaying>{};

  /// The fetch in progress, if any: tests wait for it.
  @visibleForTesting
  Future<void>? get pending => _fetch;

  /// The fetched file of [item], when whole.
  Uri? fileFor(NowPlaying item) {
    final file = File(_pathOf(item));
    return file.existsSync() ? file.uri : null;
  }

  /// Fetches [next], unless it is fetched, being fetched, or failed
  /// before: then false.
  /// Deletes the files of other episodes than [next] and [keep] (the one
  /// in the player, which may play from its file).
  bool prepare(NowPlaying next, {NowPlaying? keep}) {
    if (next == _fetching || _failed.contains(next)) return false;
    if (fileFor(next) != null) return false;
    _fetching = next;
    _fetch = _fetchFile(next, keep: keep);
    return true;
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
      try {
        await sink.addStream(response.stream);
      } finally {
        await sink.close();
      }
      // Another episode asked for meanwhile: this one is not needed.
      if (_fetching != next) return;
      await part.rename(path);
    } on Exception catch (e) {
      // Streamed then, as without the preloader.
      debugPrint('Next episode not fetched: $e');
      _failed.add(next);
    } finally {
      if (part.existsSync()) await part.delete();
      if (_fetching == next) _fetching = null;
    }
  }

  /// Deletes every file but [keepPaths], with the `.part` files left by a
  /// fetch cut short (the app closed). The `.part` of an older fetch still
  /// running goes too: its rename then fails, and it is not kept.
  Future<void> _deleteOthers({required Set<String> keepPaths}) async {
    final folder = Directory(directory);
    if (!folder.existsSync()) return;
    await for (final entry in folder.list()) {
      if (entry is! File || keepPaths.contains(entry.path)) continue;
      await entry.delete();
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
}
