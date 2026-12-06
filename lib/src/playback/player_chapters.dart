/// The chapters of the episode in the player, from the best of its sources.
/// The order of the sources is in docs/behaviour.md, "Chapters".
library;

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../data/chapters_file.dart';
import '../db/database.dart';
import '../local/id3_chapters.dart';
import '../models/chapter.dart';
import '../models/episode.dart';
import 'audio_handler.dart' show AudioUriResolver;
import 'playback.dart';

/// Reads the chapters of a local audio file.
typedef FileChapterReader = Future<List<Chapter>> Function(File file);

/// Loads the chapters of each episode that the player loads. A chapters
/// file is downloaded at most once: the database keeps its chapters.
class PlayerChapters {
  PlayerChapters({
    required this._audioUriFor,
    required this._db,
    required this._fetcher,
    this._readFile = id3Chapters,
  });

  final AudioUriResolver _audioUriFor;
  final AppDatabase _db;
  final ChaptersFileFetcher _fetcher;
  final FileChapterReader _readFile;

  final _chapters = ValueNotifier<List<Chapter>>(const []);

  /// The episode whose chapters load or show.
  NowPlaying? _current;

  /// The chapters of the episode in the player, in order. Empty while they
  /// load, and for an episode without chapters.
  ValueListenable<List<Chapter>> get chapters => _chapters;

  /// Loads the chapters of each episode of [nowPlaying].
  void follow(ValueListenable<NowPlaying?> nowPlaying) {
    void changed() => _show(nowPlaying.value);
    nowPlaying.addListener(changed);
    changed();
  }

  /// The chapters of [item]. The file that plays comes first: its chapters
  /// match it, also with ads inserted by the server.
  Future<List<Chapter>> load(NowPlaying item) async {
    final source = _audioUriFor(item.podcast, item.episode);
    if (source.isScheme('file')) {
      final inFile = await _readFile(File.fromUri(source));
      if (inFile.isNotEmpty) return inFile;
    }
    if (item.episode.chaptersUrl case final url?) {
      final fromUrl = await _chaptersFile(item, url);
      if (fromUrl.isNotEmpty) return fromUrl;
    }
    return item.episode.chapters;
  }

  /// The chapters of the file at [url]: stored, else downloaded and stored.
  /// Empty when the download fails: the next play tries again.
  Future<List<Chapter>> _chaptersFile(NowPlaying item, Uri url) async {
    final key = episodeKey(item.podcast.feedUrl, item.episode.guid);
    final row = await (_db.select(
      _db.episodes,
    )..where((e) => e.episodeKey.equals(key))).getSingleOrNull();
    if (row?.fetchedChapters case final stored?
        when row?.chaptersUrl == url.toString()) {
      return decodeChapters(stored);
    }
    final List<Chapter> chapters;
    try {
      chapters = await _fetcher.fetchChapters(url);
    } on Exception catch (e) {
      debugPrint('Chapters of ${item.episode.title}: $e');
      return const [];
    }
    // Only while the feed still gives this file.
    await (_db.update(_db.episodes)..where(
          (e) => e.episodeKey.equals(key) & e.chaptersUrl.equals('$url'),
        ))
        .write(
          EpisodesCompanion(fetchedChapters: Value(encodeChapters(chapters))),
        );
    return chapters;
  }

  void _show(NowPlaying? item) {
    if (item == _current) return;
    _current = item;
    _chapters.value = const [];
    if (item == null) return;
    unawaited(
      load(item).then((chapters) {
        // Another episode may have come while these loaded.
        if (_current == item) _chapters.value = chapters;
      }),
    );
  }
}
