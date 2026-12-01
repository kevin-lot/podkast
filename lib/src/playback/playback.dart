import 'package:flutter/foundation.dart';

import '../models/episode.dart';
import '../models/podcast.dart';
import 'listening_history.dart';
import 'podcast_sound.dart';
import 'sleep_timer.dart';

/// The episode loaded in the player, with the show it belongs to.
@immutable
class NowPlaying {
  const NowPlaying({required this.episode, required this.podcast});

  final Episode episode;
  final Podcast podcast;

  Uri? get artworkUrl => episode.imageUrl ?? podcast.artworkUrl;

  @override
  bool operator ==(Object other) =>
      other is NowPlaying &&
      other.episode == episode &&
      other.podcast == podcast;

  @override
  int get hashCode => Object.hash(episode, podcast);
}

enum PlayerPhase { idle, loading, ready, completed }

/// Player state that changes on events, not on every position tick.
@immutable
class PlaybackStatus {
  const PlaybackStatus({
    this.playing = false,
    this.phase = PlayerPhase.idle,
    this.duration,
    this.bufferedPosition = Duration.zero,
    this.speed = 1.0,
    this.error,
  });

  final bool playing;
  final PlayerPhase phase;
  final Duration? duration;
  final Duration bufferedPosition;
  final double speed;

  /// Set when the current episode could not be played.
  final String? error;

  bool get isLoading => phase == PlayerPhase.loading;

  PlaybackStatus copyWith({
    bool? playing,
    PlayerPhase? phase,
    Duration? duration,
    Duration? bufferedPosition,
    double? speed,
    String? error,
    bool clearError = false,
  }) => PlaybackStatus(
    playing: playing ?? this.playing,
    phase: phase ?? this.phase,
    duration: duration ?? this.duration,
    bufferedPosition: bufferedPosition ?? this.bufferedPosition,
    speed: speed ?? this.speed,
    error: clearError ? null : error ?? this.error,
  );

  @override
  bool operator ==(Object other) =>
      other is PlaybackStatus &&
      other.playing == playing &&
      other.phase == phase &&
      other.duration == duration &&
      other.bufferedPosition == bufferedPosition &&
      other.speed == speed &&
      other.error == error;

  @override
  int get hashCode =>
      Object.hash(playing, phase, duration, bufferedPosition, speed, error);
}

/// A volume that isn't the phone's: a Cast speaker's, from 0 to 1.
abstract interface class RemoteVolume implements Listenable {
  /// Null while unknown.
  double? get volume;
  Future<void> setVolume(double volume);
}

/// What the UI needs from the audio player.
abstract interface class Playback {
  /// Saved listening progress, updated as episodes play.
  ListeningHistory get history;

  /// Each podcast's speed and boost, applied to its episodes.
  PodcastSoundStore get sounds;

  /// Whether [setBoost] can make anything louder here (Android).
  bool get canBoost;

  ValueListenable<NowPlaying?> get nowPlaying;
  ValueListenable<PlaybackStatus> get status;

  /// Updated several times per second while playing.
  ValueListenable<Duration> get position;

  /// Loads [episode] and starts playing it. The episode it replaces, unless
  /// finished, goes first in the queue; [episode] leaves the queue.
  Future<void> playEpisode(Episode episode, Podcast podcast);

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);

  /// Seeks relative to the current position, clamped to the episode.
  Future<void> seekBy(Duration offset);

  /// The speed, kept for the podcast playing.
  Future<void> setSpeed(double speed);

  /// The gain boost in dB (see `boostLevels`), kept for the podcast
  /// playing.
  Future<void> setBoost(int db);
  Future<void> stop();

  /// Episodes to play after the current one, in order.
  ValueListenable<List<NowPlaying>> get upNext;

  /// Adds to the end of the queue (moving it there if already queued).
  /// With nothing in the player, plays it instead.
  Future<void> addToQueue(Episode episode, Podcast podcast);

  /// Puts the episode first in the queue; with nothing in the player,
  /// plays it instead.
  Future<void> playNext(Episode episode, Podcast podcast);
  Future<void> removeFromQueue(int index);

  /// Moves the item at [from] so it ends up at index [to].
  Future<void> moveInQueue(int from, int to);
  Future<void> clearQueue();

  /// Plays the first queued episode now.
  Future<void> skipToNext();

  /// Sends the phone's volume keys and the system volume panel to [remote]
  /// (a Cast speaker) instead of the phone's speaker; null: back to the
  /// phone.
  void routeVolumeTo(RemoteVolume? remote);

  /// Marks [episode] as played. The episode in the player leaves it, as
  /// when it ends: the next queued one takes its place (playing if it was
  /// playing, else paused), or the player empties.
  Future<void> markPlayed(Episode episode, Podcast podcast);

  /// Plays the queued episode at [index] now; the episode it replaces goes
  /// first in the queue (unless it was finished), to resume after.
  Future<void> playFromQueue(int index);

  /// The running sleep timer, if any.
  ValueListenable<SleepTimerState?> get sleepTimer;

  /// Pauses after [duration] of listening.
  void setSleepTimer(Duration duration);

  /// Pauses when the current episode ends (and doesn't start the next).
  void setSleepTimerToEndOfEpisode();
  void cancelSleepTimer();
}
