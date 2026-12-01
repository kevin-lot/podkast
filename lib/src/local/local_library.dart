import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../data/episode_source.dart';
import '../data/rss_feed.dart';
import '../db/database.dart';
import '../library/podcast_stats.dart';
import '../library/stored_feeds.dart';
import '../models/podcast.dart';
import '../playback/listening_history.dart';
import 'audio_files_permission.dart';
import 'folder_preference.dart';
import 'local_scanner.dart';
import 'local_show_store.dart';

export 'audio_files_permission.dart';
export 'folder_preference.dart';

/// The podcasts found in a folder of audio files, stored in the database
/// like the online feeds: [Podcasts] and [Episodes] rows under `file:` feed
/// URLs, with [LocalFiles] for what each scan read.
///
/// Also an [EpisodeSource], so a local show opens in the same podcast screen
/// as an online one. Rules:
/// - the stored shows are shown at once, then the folder is scanned: at
///   startup, on each return to the app, on a pull, and a show's folder when
///   its page opens;
/// - a scan only reads new or changed files (see [LocalScanner]), and only
///   writes when something changed;
/// - a file gone from the folder is deleted, with its listening progress and
///   its place in the queue;
/// - a missing folder (unmounted card, revoked permission) changes nothing:
///   it's reported, the rows stay;
/// - changing folders forgets the old folder's rows, not its progress:
///   coming back to it resumes where you were.
class LocalLibrary extends ChangeNotifier implements EpisodeSource {
  LocalLibrary({
    required this._db,
    required this._scanner,
    required this._permission,
    required this._folderPreference,
    this._defaultFolder = defaultPodcastsFolder,
    this._history,
    this._onFilesGone,
    DateTime Function()? clock,
  }) : _stored = StoredFeeds(_db),
       _rows = LocalShowStore(_db, clock: clock);

  final AppDatabase _db;
  final StoredFeeds _stored;
  final LocalShowStore _rows;
  final LocalScanner _scanner;
  final AudioFilesPermission _permission;
  final FolderPreference _folderPreference;
  final String Function() _defaultFolder;

  /// When set, progress saved for files that disappeared from the folder is
  /// forgotten after each successful scan.
  final ListeningHistory? _history;

  /// Told the audio files that disappeared from the folder (to drop them
  /// from the queue).
  final Future<void> Function(Set<Uri> audioUrls)? _onFilesGone;

  String? _folder;
  LocalAccess _access = LocalAccess.unknown;
  List<PodcastFeed>? _shows;
  bool _scanning = false;
  bool _folderMissing = false;
  AppLifecycleListener? _lifecycle;

  /// Single-show scans in flight, shared by concurrent callers.
  final _inFlight = <Uri, Future<void>>{};

  /// The scanned folder; `null` until [init] has run.
  String? get folder => _folder;
  LocalAccess get access => _access;

  /// The stored shows, `null` before the first scan of the folder.
  List<PodcastFeed>? get shows => _shows;
  bool get isScanning => _scanning;
  bool get folderMissing => _folderMissing;

  /// Loads the folder setting and, if access is already granted, the stored
  /// shows, then scans the folder.
  Future<void> init() async {
    final folder = _folder = await _folderPreference.load() ?? _defaultFolder();
    _access = await _permission.check();
    if (_access != LocalAccess.granted) return notifyListeners();
    _shows = await _rows.storedShows(folder);
    notifyListeners();
    await rescan();
  }

  /// Rescans the folder each time the app comes back to the foreground.
  void rescanOnResume() {
    _lifecycle ??= AppLifecycleListener(onResume: rescan);
  }

  Future<void> requestAccess() async {
    if (_access == LocalAccess.permanentlyDenied) {
      await _permission.openSettings();
      // The user may come back having granted it.
      _access = await _permission.check();
    } else {
      _access = await _permission.request();
    }
    notifyListeners();
    if (_access == LocalAccess.granted) await rescan();
  }

  /// Rescans the whole folder.
  Future<void> rescan() async {
    final folder = _folder;
    if (folder == null || _access != LocalAccess.granted || _scanning) return;
    _scanning = true;
    notifyListeners();
    try {
      final prefix = folderUrl(folder);
      final known = await _rows.knownFiles((feed) => feed.startsWith(prefix));
      final shows = await _scanner.scanAll(folder, known: known);
      await _db.transaction(() async {
        for (final show in shows) {
          await _rows.store(show);
        }
        final found = {for (final s in shows) s.podcast.feedUrl.toString()};
        await _rows.delete(
          (feed) => feed.startsWith(prefix) && !found.contains(feed),
        );
      });
      await _forgetGone(
        inFeed: (feed) => feed.startsWith(prefix),
        known: known,
        found: shows,
      );
      _shows = await _rows.storedShows(folder);
      _folderMissing = false;
    } on LocalFolderMissing {
      // Possibly an unmounted card or a revoked permission, not a deletion:
      // keep the rows and the history.
      _shows = const [];
      _folderMissing = true;
    } finally {
      _scanning = false;
      notifyListeners();
    }
  }

  Future<void> changeFolder(String path) async {
    if (_folder case final old?) {
      final prefix = folderUrl(old);
      // Its files are still there: what's queued or playing stays.
      await _db.transaction(
        () => _rows.delete((feed) => feed.startsWith(prefix), keepInUse: true),
      );
    }
    _folder = path;
    _shows = null;
    notifyListeners();
    await _folderPreference.save(path);
    await rescan();
  }

  @override
  Stream<PodcastFeed?> watch(Podcast podcast) => _stored.watch(podcast.feedUrl);

  /// Rescans the show's folder: cheap, only new or changed files are read.
  @override
  Future<void> refresh(Podcast podcast, {bool force = false}) =>
      scanShow(podcast.feedUrl);

  @override
  Stream<PodcastStats> watchStats(Podcast podcast) =>
      _stored.watchStats(podcast.feedUrl);

  /// Scans one show's folder and stores it.
  Future<void> scanShow(Uri feedUrl) {
    // A block body: `remove` returns this very future, and `whenComplete`
    // would wait for it, forever.
    return _inFlight[feedUrl] ??= _scanShow(feedUrl).whenComplete(() {
      _inFlight.remove(feedUrl);
    });
  }

  Future<void> _scanShow(Uri feedUrl) async {
    final folder = _folder;
    if (folder == null || !feedUrl.isScheme('file')) {
      throw FeedException('Not a local podcast: $feedUrl');
    }
    final url = feedUrl.toString();
    final known = await _rows.knownFiles((feed) => feed == url);
    final ScannedShow show;
    try {
      show = await _scanner.scanShow(
        folder,
        feedUrl.toFilePath(),
        known: known,
      );
    } on LocalFolderMissing catch (e) {
      throw FeedException('Folder not found: ${e.path}');
    }
    // The scanner names the show from the folder: same URL, normalized.
    final stored = show.podcast.feedUrl.toString();
    if (!await _db.transaction(() => _rows.store(show))) return;
    await _forgetGone(
      inFeed: (feed) => feed == stored,
      known: known,
      found: [show],
    );
    _shows = await _rows.storedShows(folder);
    notifyListeners();
  }

  /// Forgets the progress of files under the scanned feeds that the scan
  /// didn't find (deleted, renamed or moved files), and tells
  /// [_onFilesGone] those it had stored.
  Future<void> _forgetGone({
    required bool Function(String feedUrl) inFeed,
    required KnownFiles known,
    required List<ScannedShow> found,
  }) async {
    final present = {
      for (final show in found)
        for (final file in show.files) file.path,
    };
    await _history?.forgetWhere(
      (feed, guid) => inFeed(feed) && !present.contains(guid),
    );
    final gone = {
      for (final file in known.values)
        if (!present.contains(file.path)) file.episode.audioUrl,
    };
    if (gone.isNotEmpty) await _onFilesGone?.call(gone);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }
}
