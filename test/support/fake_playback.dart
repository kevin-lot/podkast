/// A player that records calls instead of playing.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/playback/listening_history.dart';
import 'package:podkast/src/library/settings.dart';
import 'package:podkast/src/playback/playback.dart';
import 'package:podkast/src/playback/podcast_sound.dart';
import 'package:podkast/src/playback/sleep_timer.dart';

/// In-memory [Playback] that records calls and updates state instantly.
class FakePlayback implements Playback {
  FakePlayback({ListeningHistory? history})
    : history = history ?? ListeningHistory(InMemoryProgressStore());

  final calls = <String>[];

  @override
  final ListeningHistory history;

  @override
  final ValueNotifier<NowPlaying?> nowPlaying = ValueNotifier(null);

  @override
  final ValueNotifier<PlaybackStatus> status = ValueNotifier(
    const PlaybackStatus(),
  );

  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);

  @override
  Future<void> playEpisode(Episode episode, Podcast podcast) async {
    calls.add('playEpisode ${episode.guid}');
    final next = NowPlaying(episode: episode, podcast: podcast);
    final current = nowPlaying.value;
    // Like the real player: an unfinished current episode goes first in the
    // queue, and the started one leaves it.
    final finished =
        current != null &&
        (history.progressOf(current.podcast, current.episode)?.isFinished ??
            false);
    upNext.value = [
      if (current != null && current != next && !finished) current,
      ...upNext.value.where((i) => i != next && i != current),
    ];
    nowPlaying.value = next;
    position.value = Duration.zero;
    status.value = PlaybackStatus(
      playing: true,
      phase: PlayerPhase.ready,
      duration: episode.duration,
      speed: sounds.of(podcast.feedUrl).speed,
    );
  }

  @override
  Future<void> play() async {
    calls.add('play');
    status.value = status.value.copyWith(playing: true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    status.value = status.value.copyWith(playing: false);
  }

  @override
  Future<void> seek(Duration to) async {
    calls.add('seek ${to.inSeconds}');
    position.value = to;
  }

  @override
  Future<void> seekBy(Duration offset) async {
    calls.add('seekBy ${offset.inSeconds}');
    position.value += offset;
  }

  @override
  Future<void> setSpeed(double speed) async {
    calls.add('setSpeed $speed');
    if (nowPlaying.value case final current?) {
      await sounds.setSpeed(current.podcast.feedUrl, speed);
    }
    status.value = status.value.copyWith(speed: speed);
  }

  @override
  final sounds = PodcastSoundStore(MemorySettings());

  @override
  bool canBoost = true;

  @override
  Future<void> setBoost(int db) async {
    calls.add('setBoost $db');
    if (nowPlaying.value case final current?) {
      await sounds.setBoost(current.podcast.feedUrl, db);
    }
  }

  /// Where the volume keys go: null for the phone.
  RemoteVolume? remoteVolume;

  @override
  void routeVolumeTo(RemoteVolume? remote) => remoteVolume = remote;

  @override
  Future<void> markPlayed(Episode episode, Podcast podcast) async {
    calls.add('markPlayed ${episode.guid}');
    if (nowPlaying.value?.episode == episode) {
      final queue = upNext.value;
      nowPlaying.value = queue.firstOrNull;
      upNext.value = queue.skip(1).toList();
    }
    await history.markPlayed(podcast, episode);
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    nowPlaying.value = null;
  }

  @override
  final ValueNotifier<List<NowPlaying>> upNext = ValueNotifier(const []);

  @override
  Future<void> addToQueue(Episode episode, Podcast podcast) async {
    calls.add('addToQueue ${episode.guid}');
    if (nowPlaying.value == null) return playEpisode(episode, podcast);
    final item = NowPlaying(episode: episode, podcast: podcast);
    if (item == nowPlaying.value) return;
    upNext.value = [...upNext.value.where((i) => i != item), item];
  }

  @override
  Future<void> playNext(Episode episode, Podcast podcast) async {
    calls.add('playNext ${episode.guid}');
    if (nowPlaying.value == null) return playEpisode(episode, podcast);
    final item = NowPlaying(episode: episode, podcast: podcast);
    if (item == nowPlaying.value) return;
    upNext.value = [item, ...upNext.value.where((i) => i != item)];
  }

  @override
  Future<void> removeFromQueue(int index) async {
    calls.add('removeFromQueue $index');
    upNext.value = [...upNext.value]..removeAt(index);
  }

  @override
  Future<void> moveInQueue(int from, int to) async {
    calls.add('moveInQueue $from $to');
    final items = [...upNext.value];
    items.insert(to, items.removeAt(from));
    upNext.value = items;
  }

  @override
  Future<void> clearQueue() async {
    calls.add('clearQueue');
    upNext.value = const [];
  }

  @override
  Future<void> skipToNext() async {
    calls.add('skipToNext');
    if (upNext.value.isEmpty) return;
    // Moving on: the current episode doesn't go back in the queue.
    nowPlaying.value = upNext.value.first;
    upNext.value = upNext.value.sublist(1);
    position.value = Duration.zero;
    status.value = status.value.copyWith(playing: true);
  }

  @override
  Future<void> playFromQueue(int index) async {
    calls.add('playFromQueue $index');
    final picked = upNext.value[index];
    await playEpisode(picked.episode, picked.podcast);
    calls.removeLast(); // Keep 'playFromQueue' as the last call.
  }

  @override
  final ValueNotifier<SleepTimerState?> sleepTimer = ValueNotifier(null);

  @override
  void setSleepTimer(Duration duration) {
    calls.add('setSleepTimer ${duration.inMinutes}');
    sleepTimer.value = SleepTimerState(remaining: duration);
  }

  @override
  void setSleepTimerToEndOfEpisode() {
    calls.add('setSleepTimerToEndOfEpisode');
    sleepTimer.value = const SleepTimerState(
      remaining: Duration(minutes: 30),
      endOfEpisode: true,
    );
  }

  @override
  void cancelSleepTimer() {
    calls.add('cancelSleepTimer');
    sleepTimer.value = null;
  }
}
