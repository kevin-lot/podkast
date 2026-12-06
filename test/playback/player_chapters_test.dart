import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/stored_feeds.dart';
import 'package:podkast/src/models/chapter.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/playback/playback.dart';
import 'package:podkast/src/playback/player_chapters.dart';

import '../support/fakes.dart';

const _inFeed = [Chapter(start: Duration.zero, title: 'Podlove')];
const _inFile = [Chapter(start: Duration.zero, title: 'ID3')];
const _inJson = [Chapter(start: Duration.zero, title: 'JSON')];
const _newInFeed = [Chapter(start: Duration.zero, title: 'New Podlove')];

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late FakeChaptersFetcher network;
  late List<String> filesRead;
  Uri? downloaded;

  final episode = Episode(
    audioUrl: nullSafetyEpisode.audioUrl,
    chapters: _inFeed,
    chaptersUrl: Uri.parse('https://example.com/1.json'),
    guid: nullSafetyEpisode.guid,
    title: nullSafetyEpisode.title,
  );
  final item = NowPlaying(episode: episode, podcast: dartPodcast);

  PlayerChapters chapters({List<Chapter> inFile = _inFile}) => PlayerChapters(
    audioUriFor: (_, episode) => downloaded ?? episode.audioUrl,
    db: db,
    fetcher: network,
    readFile: (file) async {
      filesRead.add(file.path);
      return inFile;
    },
  );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    network = FakeChaptersFetcher(chapters: _inJson);
    filesRead = [];
    downloaded = null;
    await StoredFeeds(db).keep(dartPodcast, episode);
  });
  tearDown(() => db.close());

  test('streamed: the chapters file first, read once', () async {
    expect(await chapters().load(item), _inJson);
    expect(await chapters().load(item), _inJson);
    expect(network.asked, [episode.chaptersUrl]);
    expect(filesRead, isEmpty);
  });

  test('the chapters file fails: the feed chapters, and a new try at the '
      'next play', () async {
    network.offline = true;
    expect(await chapters().load(item), _inFeed);
    network.offline = false;
    expect(await chapters().load(item), _inJson);
    expect(network.asked, hasLength(2));
  });

  test('an empty chapters file: the feed chapters, and a new try at the '
      'next play', () async {
    network.chapters = const [];
    expect(await chapters().load(item), _inFeed);
    expect(await chapters().load(item), _inFeed);
    expect(network.asked, hasLength(2));
  });

  test('the stored row wins over the episode in the player', () async {
    await db
        .update(db.episodes)
        .write(
          EpisodesCompanion(
            chapters: Value(encodeChapters(_newInFeed)),
            chaptersUrl: const Value(null),
          ),
        );
    expect(await chapters().load(item), _newInFeed);
    expect(network.asked, isEmpty);
  });

  test('downloaded: the chapters of the file first', () async {
    downloaded = Uri.file('/data/downloads/1.mp3');
    expect(await chapters().load(item), _inFile);
    expect(filesRead, ['/data/downloads/1.mp3']);
    expect(network.asked, isEmpty);

    // A file without chapters: the chapters file, then the feed.
    expect(await chapters(inFile: const []).load(item), _inJson);
  });

  test(
    'follows the player, and drops the chapters of the episode before',
    () async {
      final nowPlaying = ValueNotifier<NowPlaying?>(null);
      final store = chapters()..follow(nowPlaying);
      expect(store.chapters.value, isEmpty);

      downloaded = Uri.file('/data/downloads/1.mp3');
      nowPlaying.value = item;
      await pumpEventQueue();
      expect(store.chapters.value, _inFile);

      nowPlaying.value = null;
      expect(store.chapters.value, isEmpty);
    },
  );
}
