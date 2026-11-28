/// The podcasts folder on the device, without files or permissions.
library;

import 'dart:async';

import 'package:podkast/src/data/rss_feed.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/local/local_library.dart';
import 'package:podkast/src/local/local_scanner.dart';
import 'package:podkast/src/playback/listening_history.dart';

/// Returns canned shows instead of reading the disk.
class FakeScanner extends LocalScanner {
  FakeScanner({this.shows = const [], this.missing = const {}})
    : super(artworkCachePath: '/unused');

  List<PodcastFeed> shows;

  /// Folders that don't exist.
  Set<String> missing;
  final scanned = <String>[];

  /// The files each scan was told it knew, by path.
  final knownSeen = <KnownFiles>[];

  /// The files of every scan, size and modification time aside: [shows]'
  /// episodes, all unchanged since 1 January 2026 unless set here.
  final modified = <String, DateTime>{};

  @override
  Future<List<ScannedShow>> scanAll(
    String rootPath, {
    KnownFiles known = const {},
  }) async {
    scanned.add(rootPath);
    knownSeen.add(known);
    if (missing.contains(rootPath)) throw LocalFolderMissing(rootPath);
    final prefix = Uri.directory(rootPath).toString();
    return [
      for (final show in shows)
        if (show.podcast.feedUrl.toString().startsWith(prefix))
          _scanned(show, known),
    ];
  }

  @override
  Future<ScannedShow> scanShow(
    String rootPath,
    String showPath, {
    KnownFiles known = const {},
  }) async {
    knownSeen.add(known);
    if (missing.contains(showPath)) throw LocalFolderMissing(showPath);
    final show = shows.firstWhere(
      (show) => show.podcast.feedUrl == Uri.directory(showPath),
    );
    return _scanned(show, known);
  }

  ScannedShow _scanned(PodcastFeed show, KnownFiles known) {
    var read = 0;
    final files = [
      for (final episode in show.episodes)
        ScannedFile(
          episode: episode,
          sizeInBytes: episode.sizeInBytes ?? 0,
          modified: modified[episode.guid] ?? DateTime(2026),
        ),
    ];
    final result = [
      for (final file in files)
        if (known[file.path] case final before?
            when before.isCurrent(file.sizeInBytes, file.modified))
          before
        else
          () {
            read++;
            return file;
          }(),
    ];
    return ScannedShow(podcast: show.podcast, files: result, filesRead: read);
  }
}

class FakePermission implements AudioFilesPermission {
  FakePermission(this.status, {this.onRequest = LocalAccess.granted});

  LocalAccess status;

  /// What the user answers to the system dialog.
  LocalAccess onRequest;
  var requests = 0;
  var settingsOpened = 0;

  @override
  Future<LocalAccess> check() async => status;

  @override
  Future<LocalAccess> request() async {
    requests++;
    return status = onRequest;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

class MemoryFolderPreference implements FolderPreference {
  MemoryFolderPreference([this.path]);

  String? path;

  @override
  Future<String?> load() async => path;

  @override
  Future<void> save(String path) async => this.path = path;
}

LocalLibrary fakeLibrary({
  required AppDatabase db,
  FakeScanner? scanner,
  FakePermission? permission,
  MemoryFolderPreference? folder,
  ListeningHistory? history,
  Future<void> Function(Set<Uri> audioUrls)? onFilesGone,
}) => LocalLibrary(
  db: db,
  scanner: scanner ?? FakeScanner(),
  permission: permission ?? FakePermission(LocalAccess.granted),
  folderPreference: folder ?? MemoryFolderPreference(),
  defaultFolder: () => '/music/Podcasts',
  history: history,
  onFilesGone: onFilesGone,
);
