/// A [PodkastAudioHandler] on a fake audio backend, set up afresh for each
/// test, and the podcast and episodes the player tests use.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show AudioPlayer;
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:podkast/src/library/settings.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/playback/audio_handler.dart';
import 'package:podkast/src/playback/audio_player.dart';
import 'package:podkast/src/playback/listening_history.dart';
import 'package:podkast/src/playback/playback_log.dart';
import 'package:podkast/src/playback/podcast_sound.dart';

import 'fake_audio_platform.dart';

final podcast = Podcast(
  title: 'Example Show',
  feedUrl: Uri.parse('https://example.com/feed.xml'),
);

Episode anEpisode(String id) => Episode(
  guid: id,
  title: 'Episode $id',
  audioUrl: Uri.parse('https://example.com/$id.mp3'),
);

/// just_audio advances the position by wall-clock time while playing.
Matcher around(Duration expected) => isA<Duration>().having(
  (d) => (d - expected).inMilliseconds.abs(),
  'distance from $expected in ms',
  lessThan(500),
);

/// A player, its fake native backend and its listening history: new for
/// each test of the group that calls [HandlerFixture.setUp].
class HandlerFixture {
  HandlerFixture._();

  /// Registers the set-up and tear-down of each test.
  factory HandlerFixture.setUp() {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fixture = HandlerFixture._();
    setUp(fixture._create);
    tearDown(() => fixture.handler.dispose());
    return fixture;
  }

  late FakeJustAudioPlatform platform;
  late InMemoryProgressStore store;
  late ListeningHistory history;
  late PodkastAudioHandler handler;
  late PodcastSoundStore sounds;
  late FakeLoudnessBoost boost;
  late PlaybackLog log;

  void _create() {
    platform = FakeJustAudioPlatform();
    JustAudioPlatform.instance = platform;
    store = InMemoryProgressStore();
    history = ListeningHistory(store);
    sounds = PodcastSoundStore(MemorySettings());
    boost = FakeLoudnessBoost();
    log = PlaybackLog.memory();
    handler = PodkastAudioHandler(
      history: history,
      sounds: sounds,
      boost: boost,
      log: log,
      player: newPlayer(),
    );
  }

  /// A player that leaves interruptions and the audio session alone.
  AudioPlayer newPlayer() => createAudioPlayer(
    handleInterruptions: false,
    handleAudioSessionActivation: false,
  );

  String key(Episode episode) => ListeningHistory.keyFor(podcast, episode);
}

/// Records the gains set, in dB.
class FakeLoudnessBoost implements LoudnessBoost {
  final gains = <int>[];

  @override
  Future<void> setGain(int db) async => gains.add(db);
}
