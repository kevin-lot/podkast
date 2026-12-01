/// Saving a whole podcast into the device folder: see [PodcastArchive].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/podcast_index_client.dart' show PodcastIndexClient;
import '../local/local_scanner.dart' show audioMimeTypes, savedCoverFile;
import '../models/episode.dart';
import '../models/podcast.dart';
import 'downloads.dart';

/// A save in progress, or just ended.
class ArchiveJob {
  ArchiveJob({required this.total});

  /// Episodes to save (those not in the folder yet).
  final int total;
  int saved = 0;
  int failed = 0;

  /// Of [failed], those a server refused for asking too much (HTTP 429):
  /// worth saving again later.
  int limited = 0;
  bool cancelled = false;

  /// While a busy server is waited for: when the next try goes.
  DateTime? waitingUntil;

  int get handled => saved + failed;

  /// Ends a wait early, on cancel.
  Completer<void>? _wake;
}

/// Copies a podcast, every episode, into the device folder, to keep it even
/// when its server goes: the podcasts folder then lists it like any show it
/// holds (see `LocalLibrary`).
///
/// A one-off copy, made by hand once a podcast is over: the online podcast
/// knows nothing of it, nothing syncs. Saving again adds only the episodes
/// not in the folder yet (the names are the same each time).
///
/// Layout, read back by `LocalScanner`: `<folder>/<podcast title>/` holds
/// `<yyyy-mm-dd> - <episode title>.<ext>` files, oldest first in a listing,
/// and `cover.jpg` when the podcast has artwork. An episode already
/// downloaded in the app is copied, the others are fetched (into
/// [_tempDirectory], then copied: a file cut short never lands in the
/// folder). One at a time; a failed episode is counted, the rest go on.
///
/// Gentle with servers, which limit downloads (Ausha answers 429, without
/// saying for how long): [pause] between two fetches; a busy server (429,
/// 5xx) or a dropped connection is tried again after its `Retry-After`, or
/// else after each of [retryDelays], from the feed's URL each time (its
/// redirect hands out a fresh link). A server asking to wait more than
/// [maxWait], or still refusing after the last delay, is left for this
/// save: its other episodes fail at once, to save again later.
class PodcastArchive extends ChangeNotifier {
  PodcastArchive({
    required this._downloads,
    required this._tempDirectory,
    required this._coversDirectory,
    http.Client? httpClient,
    this.pause = const Duration(seconds: 3),
    this.retryDelays = const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
    ],
    this.maxWait = const Duration(minutes: 5),
  }) : _http = httpClient ?? http.Client();

  final Duration pause;
  final List<Duration> retryDelays;
  final Duration maxWait;

  final DownloadManager _downloads;
  final String _tempDirectory;

  /// Where a cover goes when the folder refuses images: see
  /// `savedCoverFile`.
  final String _coversDirectory;
  final http.Client _http;
  final _jobs = <Uri, ArchiveJob>{};

  /// The save of [podcast] in progress, if any.
  ArchiveJob? jobFor(Podcast podcast) => _jobs[podcast.feedUrl];

  /// Where [podcast] goes under [root].
  static String folderFor(String root, Podcast podcast) =>
      '${_withoutSlash(root)}/${safeFileName(podcast.title)}';

  /// The file each episode goes to, oldest first; two episodes with the
  /// same date and title get " (2)", " (3)".
  static List<(Episode, String)> targets(
    String root,
    Podcast podcast,
    List<Episode> episodes,
  ) {
    final folder = folderFor(root, podcast);
    // Stable: undated episodes keep the feed's order, so names don't move.
    final oldestFirst = [...episodes];
    mergeSort(oldestFirst, compare: _byDate);
    final used = <String>{};
    return [
      for (final episode in oldestFirst)
        (episode, '$folder/${_unique(fileNameFor(episode), used)}'),
    ];
  }

  /// The episodes of [podcast] not in the folder yet.
  static List<Episode> missing(
    String root,
    Podcast podcast,
    List<Episode> episodes,
  ) => [
    for (final (episode, path) in targets(root, podcast, episodes))
      if (!File(path).existsSync()) episode,
  ];

  /// Saves the [episodes] of [podcast] not in [root] yet; resolves when
  /// done or cancelled, with the job's counts.
  Future<ArchiveJob> save(
    Podcast podcast,
    List<Episode> episodes, {
    required String root,
  }) async {
    if (_jobs[podcast.feedUrl] case final running?) return running;
    final todo = [
      for (final (episode, path) in targets(root, podcast, episodes))
        if (!File(path).existsSync()) (episode, path),
    ];
    final job = _jobs[podcast.feedUrl] = ArchiveJob(total: todo.length);
    notifyListeners();
    final run = _Run(job);
    try {
      final folder = Directory(folderFor(root, podcast));
      await folder.create(recursive: true);
      await _saveCover(run, podcast, folder.path);
      for (final (episode, path) in todo) {
        if (job.cancelled) break;
        try {
          await _saveEpisode(run, podcast, episode, path);
          job.saved++;
        } on _Cancelled {
          break;
        } on _Limited catch (e) {
          debugPrint('Saving ${episode.audioUrl} failed: $e');
          job.failed++;
          job.limited++;
        } on Exception catch (e) {
          debugPrint('Saving ${episode.audioUrl} failed: $e');
          job.failed++;
        }
        notifyListeners();
      }
    } on FileSystemException catch (e) {
      // The folder itself can't be written: every episode fails.
      debugPrint('Saving ${podcast.title} failed: $e');
      job.failed = job.total - job.saved;
    } finally {
      _jobs.remove(podcast.feedUrl);
      notifyListeners();
    }
    return job;
  }

  /// Stops after the episode being saved, or at once while waiting.
  void cancel(Podcast podcast) {
    final job = _jobs[podcast.feedUrl];
    if (job == null) return;
    job.cancelled = true;
    if (job._wake case final wake? when !wake.isCompleted) wake.complete();
  }

  Future<void> _saveEpisode(
    _Run run,
    Podcast podcast,
    Episode episode,
    String path,
  ) async {
    if (_downloads.localFileFor(podcast, episode) case final file?) {
      await File.fromUri(file).copy(path);
      return;
    }
    final temp = File('$_tempDirectory/archive-${_hash(path)}.tmp');
    try {
      await temp.parent.create(recursive: true);
      await _fetchPatiently(run, episode.audioUrl, temp);
      await _moveInto(temp, path);
    } on Exception {
      // Never a file cut short in the folder.
      if (File(path).existsSync()) await File(path).delete();
      rethrow;
    } finally {
      if (temp.existsSync()) await temp.delete();
    }
  }

  /// Moves the fetched [temp] file to [path]: a rename when both are on
  /// the same disk (instant, and whole or not at all), else a copy.
  Future<void> _moveInto(File temp, String path) async {
    try {
      await temp.rename(path);
    } on FileSystemException {
      await temp.copy(path);
    }
  }

  /// `cover.jpg` (or the artwork's own extension), unless there's one.
  /// Android's `Podcasts/` refuses images: then it's kept in the app (see
  /// `savedCoverFile`), where the scanner looks too. Its failure doesn't
  /// matter: the files' embedded covers show instead.
  Future<void> _saveCover(_Run run, Podcast podcast, String folder) async {
    final artwork = podcast.artworkUrl;
    if (artwork == null) return;
    final extension = switch (_extensionOf(artwork.path)) {
      '.png' => '.png',
      '.webp' => '.webp',
      _ => '.jpg',
    };
    final inFolder = File('$folder/cover$extension');
    final inApp = savedCoverFile(_coversDirectory, folder);
    if (inFolder.existsSync() || inApp.existsSync()) return;
    final temp = File('$_tempDirectory/cover-${_hash(folder)}.tmp');
    try {
      await temp.parent.create(recursive: true);
      await _paced(run, artwork, temp);
      try {
        await temp.copy(inFolder.path);
      } on FileSystemException {
        await inApp.parent.create(recursive: true);
        await temp.copy(inApp.path);
      }
    } on Exception catch (e) {
      debugPrint('Cover of ${podcast.title} not saved: $e');
    } finally {
      if (temp.existsSync()) await temp.delete();
    }
  }

  /// [url] into [to], trying a busy server again (see the class).
  Future<void> _fetchPatiently(_Run run, Uri url, File to) async {
    final host = url.host;
    if (run.leftHosts.contains(host)) {
      throw _Limited('$host refused earlier downloads of this save');
    }
    for (var attempt = 0; ; attempt++) {
      try {
        await _paced(run, url, to);
        return;
      } on _Busy catch (e) {
        final delay =
            e.retryAfter ??
            (attempt < retryDelays.length ? retryDelays[attempt] : null);
        if (delay == null || delay > maxWait || attempt >= retryDelays.length) {
          if (e.status != 429) rethrow;
          run.leftHosts.add(host);
          throw _Limited('$host: $e');
        }
        debugPrint('$e: trying again in ${delay.inSeconds} s');
        await _wait(run.job, delay);
      }
    }
  }

  /// One fetch, [pause] after the one before.
  Future<void> _paced(_Run run, Uri url, File to) async {
    if (run.fetched) await _wait(run.job, pause, quietly: true);
    run.fetched = true;
    try {
      await _fetch(url, to);
    } on FileSystemException {
      rethrow;
    } on IOException catch (e) {
      throw _Busy(null, '$e');
    } on http.ClientException catch (e) {
      throw _Busy(null, '$e');
    }
  }

  /// Waits [delay], or until cancelled; shown as [ArchiveJob.waitingUntil]
  /// unless [quietly].
  Future<void> _wait(
    ArchiveJob job,
    Duration delay, {
    bool quietly = false,
  }) async {
    if (job.cancelled) throw const _Cancelled();
    if (delay > Duration.zero) {
      final wake = job._wake = Completer<void>();
      final timer = Timer(delay, wake.complete);
      if (!quietly) {
        job.waitingUntil = DateTime.now().add(delay);
        notifyListeners();
      }
      await wake.future;
      timer.cancel();
      job._wake = null;
      if (!quietly) {
        job.waitingUntil = null;
        notifyListeners();
      }
    }
    if (job.cancelled) throw const _Cancelled();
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
    if (status != 200) {
      throw HttpException('HTTP $status', uri: url);
    }
    final sink = to.openWrite();
    try {
      await sink.addStream(response.stream);
    } finally {
      await sink.close();
    }
  }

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

  /// `2026-11-25 - Title.mp3`; without a date, `Title.mp3`.
  @visibleForTesting
  static String fileNameFor(Episode episode) {
    final date = switch (episode.publishedAt?.toLocal()) {
      final d? =>
        '${d.year.toString().padLeft(4, '0')}-'
            '${d.month.toString().padLeft(2, '0')}-'
            '${d.day.toString().padLeft(2, '0')} - ',
      null => '',
    };
    return '$date${safeFileName(episode.title)}${_audioExtension(episode)}';
  }

  /// [name] without what file systems refuse (`/ \ : * ? " < > |`, control
  /// characters, trailing dots), at most 100 characters.
  static String safeFileName(String name) {
    var safe = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (safe.length > 100) safe = safe.substring(0, 100).trim();
    safe = safe.replaceFirst(RegExp(r'[. ]+$'), '');
    return safe.isEmpty ? 'Untitled' : safe;
  }

  static String _audioExtension(Episode episode) {
    final fromUrl = _extensionOf(episode.audioUrl.path);
    if (audioMimeTypes.containsKey(fromUrl)) return fromUrl;
    for (final MapEntry(:key, :value) in audioMimeTypes.entries) {
      if (value == episode.mimeType) return key;
    }
    return '.mp3';
  }

  static String _extensionOf(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot).toLowerCase();
  }

  static String _unique(String name, Set<String> used) {
    if (used.add(name.toLowerCase())) return name;
    final dot = name.lastIndexOf('.');
    for (var n = 2; ; n++) {
      final candidate = '${name.substring(0, dot)} ($n)${name.substring(dot)}';
      if (used.add(candidate.toLowerCase())) return candidate;
    }
  }

  /// Oldest first; undated last, in the feed's order.
  static int _byDate(Episode a, Episode b) {
    return switch ((a.publishedAt, b.publishedAt)) {
      (final da?, final db?) => da.compareTo(db),
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
    };
  }

  static String _withoutSlash(String path) =>
      path.endsWith('/') ? path.substring(0, path.length - 1) : path;

  static String _hash(String text) =>
      sha1.convert(utf8.encode(text)).toString();
}

/// What a save remembers between its fetches.
class _Run {
  _Run(this.job);

  final ArchiveJob job;

  /// A fetch went already: the next one waits [PodcastArchive.pause].
  bool fetched = false;

  /// Servers that kept refusing (429): not asked again in this save.
  final leftHosts = <String>{};
}

/// A busy server (429, 5xx) or a dropped connection: worth trying again.
class _Busy implements Exception {
  const _Busy(this.status, this.message, {this.retryAfter});

  final int? status;
  final String message;
  final Duration? retryAfter;

  @override
  String toString() => message;
}

/// A server limiting downloads, given up on for this save.
class _Limited implements Exception {
  const _Limited(this.message);

  final String message;

  @override
  String toString() => message;
}

class _Cancelled implements Exception {
  const _Cancelled();
}
