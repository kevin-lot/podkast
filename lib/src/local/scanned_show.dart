/// What a scan of the podcasts folder finds.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../data/rss_feed.dart' show PodcastFeed;
import '../models/episode.dart';
import '../models/podcast.dart';

/// The scanned folder doesn't exist (an unmounted card, say).
class LocalFolderMissing implements Exception {
  const LocalFolderMissing(this.path);

  final String path;

  @override
  String toString() => 'LocalFolderMissing: $path';
}

/// An audio file as scanned: its identity (path, size, modification time)
/// and what was read from it.
@immutable
class ScannedFile {
  const ScannedFile({
    required this.episode,
    required this.sizeInBytes,
    required this.modified,
    this.artist,
  });

  /// Its guid is the file path.
  final Episode episode;
  final int sizeInBytes;
  final DateTime modified;
  final String? artist;

  String get path => episode.guid;

  /// The file on disk is still the one that was read.
  bool isCurrent(int size, DateTime modified) =>
      size == sizeInBytes &&
      modified.millisecondsSinceEpoch == this.modified.millisecondsSinceEpoch;
}

/// A folder of the podcasts folder, as one show.
@immutable
class ScannedShow {
  const ScannedShow({
    required this.podcast,
    required this.files,
    this.filesRead = 0,
  });

  final Podcast podcast;

  /// Newest first: by tag date, then by file name, last first.
  final List<ScannedFile> files;

  /// How many of [files] were read, being new or changed; the others came
  /// from what the scan was told it knew.
  final int filesRead;

  List<Episode> get episodes => [for (final file in files) file.episode];

  PodcastFeed get feed => PodcastFeed(episodes: episodes, podcast: podcast);
}

/// What a previous scan read, by file path.
typedef KnownFiles = Map<String, ScannedFile>;
