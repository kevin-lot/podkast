import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:crypto/crypto.dart';

import '../models/episode.dart';
import '../models/podcast.dart';
import 'mp3_duration.dart';
import 'scanned_show.dart';

export 'scanned_show.dart';

/// Audio formats the players handle (ExoPlayer and mpv), by extension.
const audioMimeTypes = {
  '.mp3': 'audio/mpeg',
  '.m4a': 'audio/mp4',
  '.m4b': 'audio/mp4',
  '.aac': 'audio/aac',
  '.ogg': 'audio/ogg',
  '.opus': 'audio/opus',
  '.flac': 'audio/flac',
  '.wav': 'audio/wav',
};

/// Image files used as a show's cover, in order of preference.
const _coverNames = ['cover', 'folder', 'artwork', 'front'];
const _imageExtensions = ['.jpg', '.jpeg', '.png', '.webp'];

/// Title of the show grouping files placed directly in the root folder.
const looseFilesTitle = 'Local files';

/// Turns a folder of audio files into podcasts and episodes.
///
/// Layout: each subfolder of the root is one show (files in nested folders
/// belong to it too), and files directly in the root form [looseFilesTitle].
/// Titles, artist, duration and cover come from the files' tags, falling
/// back to file and folder names.
///
/// Incremental: given the files a previous scan read ([KnownFiles]), it
/// only reads those that are new or changed (size or modification time).
class LocalScanner {
  const LocalScanner({required this.artworkCachePath, this.savedCoversPath});

  /// Where embedded cover images are extracted so they can be displayed.
  final String artworkCachePath;

  /// Where covers of saved podcasts are kept when their folder refuses
  /// images (see [savedCoverFile]).
  final String? savedCoversPath;

  /// Scans every show under [rootPath], sorted by title.
  ///
  /// Runs in a background isolate: tag parsing reads files.
  Future<List<ScannedShow>> scanAll(
    String rootPath, {
    KnownFiles known = const {},
  }) {
    final (cache, covers) = (artworkCachePath, savedCoversPath);
    return Isolate.run(
      () => scanAllSync(
        rootPath,
        artworkCachePath: cache,
        savedCoversPath: covers,
        known: known,
      ),
    );
  }

  /// Scans the single show stored in [showPath] under [rootPath].
  Future<ScannedShow> scanShow(
    String rootPath,
    String showPath, {
    KnownFiles known = const {},
  }) {
    final (cache, covers) = (artworkCachePath, savedCoversPath);
    return Isolate.run(
      () => scanShowSync(
        Directory(showPath),
        isRoot: _normalize(showPath) == _normalize(rootPath),
        artworkCachePath: cache,
        savedCoversPath: covers,
        known: known,
      ),
    );
  }
}

List<ScannedShow> scanAllSync(
  String rootPath, {
  required String artworkCachePath,
  String? savedCoversPath,
  KnownFiles known = const {},
}) {
  final root = Directory(_normalize(rootPath));
  if (!root.existsSync()) throw LocalFolderMissing(root.path);
  final started = DateTime.now();

  ScannedShow scan(Directory dir, {bool isRoot = false}) => scanShowSync(
    dir,
    artworkCachePath: artworkCachePath,
    savedCoversPath: savedCoversPath,
    isRoot: isRoot,
    known: known,
  );
  final shows = [
    for (final entity in root.listSync(followLinks: false))
      if (entity is Directory && !_isHidden(entity)) scan(entity),
    scan(root, isRoot: true),
  ].where((show) => show.files.isNotEmpty).toList();

  shows.sort(
    (a, b) =>
        a.podcast.title.toLowerCase().compareTo(b.podcast.title.toLowerCase()),
  );
  _deleteUnusedCovers(artworkCachePath, shows, before: started);
  return shows;
}

/// Deletes the extracted covers that no file of [shows] uses: those of
/// files deleted or changed, or of another folder. Without it, the cache
/// only grows. Covers written since [before] stay: a show scan running at
/// the same time may have just written them.
void _deleteUnusedCovers(
  String cachePath,
  List<ScannedShow> shows, {
  required DateTime before,
}) {
  final folder = Directory(cachePath);
  if (!folder.existsSync()) return;
  final used = {
    for (final show in shows) ...[
      ?show.podcast.artworkUrl,
      for (final episode in show.episodes) ?episode.imageUrl,
    ],
  }.where((url) => url.isScheme('file')).map((url) => url.toFilePath());
  final keep = used.toSet();
  // A margin for file systems that keep the time in whole seconds.
  final limit = before.subtract(const Duration(seconds: 2));
  for (final entry in folder.listSync()) {
    if (entry is! File || keep.contains(entry.path)) continue;
    try {
      if (entry.statSync().modified.isAfter(limit)) continue;
      entry.deleteSync();
    } on FileSystemException {
      // Gone already, or not ours to delete: the next scan tries again.
    }
  }
}

ScannedShow scanShowSync(
  Directory directory, {
  required String artworkCachePath,
  String? savedCoversPath,
  bool isRoot = false,
  KnownFiles known = const {},
}) {
  final dir = Directory(_normalize(directory.path));
  if (!dir.existsSync()) throw LocalFolderMissing(dir.path);

  // The root only holds loose files; its subfolders are shows of their own.
  final entries = dir.listSync(recursive: !isRoot, followLinks: false);
  final files = [
    for (final entity in entries)
      if (entity is File &&
          !_isHidden(entity) &&
          audioMimeTypes.containsKey(_extension(entity.path)))
        entity,
  ];

  var read = 0;
  final scanned = <ScannedFile>[];
  for (final file in files) {
    final stat = file.statSync();
    if (known[file.path] case final before?
        when before.isCurrent(stat.size, stat.modified)) {
      scanned.add(before);
      continue;
    }
    read++;
    scanned.add(_readFile(file, stat, artworkCachePath));
  }
  scanned.sort(_newestFirst);

  final podcast = Podcast(
    title: isRoot ? looseFilesTitle : _basename(dir.path),
    feedUrl: Uri.directory(dir.path),
    author: _mostCommon(scanned.map((f) => f.artist)),
    artworkUrl:
        _folderCover(dir) ??
        _savedCover(savedCoversPath, dir.path) ??
        scanned.map((f) => f.episode.imageUrl).nonNulls.firstOrNull,
  );
  return ScannedShow(podcast: podcast, files: scanned, filesRead: read);
}

ScannedFile _readFile(File file, FileStat stat, String artworkCachePath) {
  AudioMetadata? tags;
  try {
    tags = readMetadata(file, getImage: true);
  } catch (_) {
    // Missing or malformed tags (parsers can throw any error on bad input):
    // the file is still playable, so fall back to its name.
  }

  final name = _withoutExtension(_basename(file.path));
  final dated = _datedName.firstMatch(name);
  return ScannedFile(
    episode: Episode(
      guid: file.path,
      title: _nonEmpty(tags?.title) ?? dated?.namedGroup('title') ?? name,
      audioUrl: Uri.file(file.path),
      mimeType: audioMimeTypes[_extension(file.path)],
      sizeInBytes: stat.size,
      duration: _duration(file, tags),
      publishedAt: _fullDate(tags?.year) ?? _dateOf(dated),
      imageUrl: _embeddedCover(tags, file, stat, artworkCachePath),
    ),
    sizeInBytes: stat.size,
    modified: stat.modified,
    artist: _nonEmpty(tags?.albumArtist) ?? _nonEmpty(tags?.artist),
  );
}

/// MP3 durations are computed from the frame headers, which is exact where
/// `audio_metadata_reader` gets some CBR files wrong (see [mp3Duration]).
Duration? _duration(File file, AudioMetadata? tags) {
  if (_extension(file.path) == '.mp3') {
    if (mp3Duration(file) case final duration?) return duration;
  }
  return switch (tags?.duration) {
    final d? when d > Duration.zero => d,
    _ => null,
  };
}

/// Dated episodes first (newest first), then by file name, last first, so
/// `ep10.mp3` comes before `ep9.mp3` like the newest-first feeds.
int _newestFirst(ScannedFile a, ScannedFile b) {
  final da = a.episode.publishedAt, db = b.episode.publishedAt;
  if (da != null && db != null && da != db) return db.compareTo(da);
  if ((da == null) != (db == null)) return da == null ? 1 : -1;
  return compareNatural(_basename(b.path), _basename(a.path));
}

/// `2026-11-25 - Title`: how saved podcasts name their files (see
/// `PodcastArchive`), the date when tags have none.
final _datedName = RegExp(
  r'^(?<y>\d{4})-(?<m>\d{2})-(?<d>\d{2}) - (?<title>.+)$',
);

DateTime? _dateOf(RegExpMatch? dated) {
  if (dated == null) return null;
  final [y, m, d] = [
    for (final g in ['y', 'm', 'd']) int.parse(dated.namedGroup(g)!),
  ];
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  return DateTime(y, m, d);
}

/// Tags often only store a year, which the reader turns into 1 January.
/// Showing "1 Jan 2024" would be wrong, so drop dates that look year-only.
DateTime? _fullDate(DateTime? date) =>
    date == null || (date.month == 1 && date.day == 1) ? null : date;

Uri? _embeddedCover(
  AudioMetadata? tags,
  File file,
  FileStat stat,
  String cachePath,
) {
  final pictures = tags?.pictures ?? const <Picture>[];
  if (pictures.isEmpty) return null;
  final picture =
      pictures
          .where((p) => p.pictureType == PictureType.coverFront)
          .firstOrNull ??
      pictures.first;

  final extension = picture.mimetype.contains('png') ? 'png' : 'jpg';
  // Keyed by file identity, so an edited file gets a fresh cover.
  final key = sha1
      .convert(utf8.encode('${file.path}|${stat.size}|${stat.modified}'))
      .toString();
  final cached = File('$cachePath/$key.$extension');
  try {
    if (!cached.existsSync()) {
      cached.parent.createSync(recursive: true);
      cached.writeAsBytesSync(picture.bytes, flush: true);
    }
    return Uri.file(cached.path);
  } on FileSystemException {
    return null;
  }
}

/// Where the cover of the podcast saved in [folderPath] is kept when the
/// folder refuses images (Android's `Podcasts/` only takes audio): one file
/// per folder under [coversPath], named from the folder's path.
File savedCoverFile(String coversPath, String folderPath) => File(
  '$coversPath/${sha1.convert(utf8.encode(_normalize(folderPath)))}.img',
);

Uri? _savedCover(String? coversPath, String folderPath) {
  if (coversPath == null) return null;
  final file = savedCoverFile(coversPath, folderPath);
  return file.existsSync() ? Uri.file(file.path) : null;
}

Uri? _folderCover(Directory dir) {
  final List<FileSystemEntity> entries;
  try {
    entries = dir.listSync(followLinks: false);
  } on FileSystemException {
    return null;
  }
  final images = {
    for (final entity in entries)
      if (entity is File && _imageExtensions.contains(_extension(entity.path)))
        _withoutExtension(_basename(entity.path)).toLowerCase(): entity,
  };
  for (final name in _coverNames) {
    if (images[name] case final file?) return Uri.file(file.path);
  }
  return null;
}

String? _mostCommon(Iterable<String?> values) {
  final counts = <String, int>{};
  for (final value in values.nonNulls) {
    counts[value] = (counts[value] ?? 0) + 1;
  }
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// Compares strings with embedded numbers by value: `ep2` < `ep10`.
int compareNatural(String a, String b) {
  final chunk = RegExp(r'\d+|\D+');
  final ca = chunk.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final cb = chunk.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < ca.length && i < cb.length; i++) {
    final na = BigInt.tryParse(ca[i]), nb = BigInt.tryParse(cb[i]);
    final result = na != null && nb != null
        ? na.compareTo(nb)
        : ca[i].compareTo(cb[i]);
    if (result != 0) return result;
  }
  return ca.length.compareTo(cb.length);
}

String _normalize(String path) =>
    path.length > 1 && path.endsWith(Platform.pathSeparator)
    ? path.substring(0, path.length - 1)
    : path;

String _basename(String path) => _normalize(path).split('/').last;

String _withoutExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? name : name.substring(0, dot);
}

String _extension(String path) {
  final name = _basename(path);
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot).toLowerCase();
}

bool _isHidden(FileSystemEntity entity) =>
    _basename(entity.path).startsWith('.');

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
