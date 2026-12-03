/// Saving a whole podcast into the device folder: see [PodcastArchive].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../local/local_scanner.dart' show audioMimeTypes, savedCoverFile;
import '../models/episode.dart';
import '../models/podcast.dart';
import 'downloads.dart';
import 'polite_fetcher.dart';

/// A save in progress, or just ended.
class ArchiveJob {
  ArchiveJob._(this.total, this._session);

  /// Episodes to save (those not in the folder yet).
  final int total;
  int saved = 0;
  int failed = 0;

  /// Of [failed], those a server refused for asking too much (HTTP 429):
  /// worth saving again later.
  int limited = 0;

  /// While a busy server is waited for: when the next try goes.
  DateTime? waitingUntil;

  /// The fetches of this save.
  final FetchSession _session;

  bool get cancelled => _session.cancelled;

  int get handled => saved + failed;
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
/// Gentle with servers, which limit downloads: the fetches go through a
/// [PoliteFetcher] (a pause between two, busy servers tried again). A
/// server that keeps refusing is left for this save: its other episodes
/// fail at once, to save again later.
class PodcastArchive extends ChangeNotifier {
  PodcastArchive({
    required this._downloads,
    required this._tempDirectory,
    required this._coversDirectory,
    PoliteFetcher? fetcher,
  }) : _fetcher = fetcher ?? PoliteFetcher();

  final DownloadManager _downloads;
  final String _tempDirectory;

  /// Where a cover goes when the folder refuses images: see
  /// `savedCoverFile`.
  final String _coversDirectory;
  final PoliteFetcher _fetcher;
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
    late final ArchiveJob job;
    final session = _fetcher.session(
      onWait: (until) {
        job.waitingUntil = until;
        notifyListeners();
      },
    );
    job = _jobs[podcast.feedUrl] = ArchiveJob._(todo.length, session);
    notifyListeners();
    try {
      final folder = Directory(folderFor(root, podcast));
      await folder.create(recursive: true);
      await _saveCover(session, podcast, folder.path);
      for (final (episode, path) in todo) {
        if (job.cancelled) break;
        try {
          await _saveEpisode(session, podcast, episode, path);
          job.saved++;
        } on FetchCancelled {
          break;
        } on HostLimited catch (e) {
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
    job?._session.cancel();
  }

  Future<void> _saveEpisode(
    FetchSession session,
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
      await session.fetch(episode.audioUrl, temp);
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
  Future<void> _saveCover(
    FetchSession session,
    Podcast podcast,
    String folder,
  ) async {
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
      await session.fetchOnce(artwork, temp);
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
