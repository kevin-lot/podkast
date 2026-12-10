import 'package:flutter/foundation.dart';

import '../models/episode.dart';
import '../models/podcast.dart';
import 'listening_history.dart';
import 'podcast_sound.dart';
import 'sleep_timer.dart';

/// What the UI needs from the audio player.
abstract interface class Playback {
  /// Whether [setBoost] can make anything louder here (Android).
  bool get canBoost;

  /// Saved listening progress, updated as episodes play.
  ListeningHistory get history;

  ValueListenable<NowPlaying?> get nowPlaying;

  /// Updated several times per second while playing.
  ValueListenable<Duration> get position;

  /// The running sleep timer, if any.
  ValueListenable<SleepTimerState?> get sleepTimer;

  /// Each podcast's speed and boost, applied to its episodes.
  PodcastSoundStore get sounds;

  ValueListenable<PlaybackStatus> get status;

  /// Episodes to play after the current one, in order.
  ValueListenable<List<NowPlaying>> get upNext;

  /// Adds to the end of the queue (moving it there if already queued).
  /// With nothing in the player, plays it instead.
  Future<void> addToQueue(Episode episode, Podcast podcast);

  void cancelSleepTimer();
  Future<void> clearQueue();

  /// Marks [episode] as played. In the player, it leaves as at its end: the
  /// next queued one takes its place, or the player empties.
  Future<void> markPlayed(Episode episode, Podcast podcast);

  /// Moves the item at [from] so it ends up at index [to].
  Future<void> moveInQueue(int from, int to);

  Future<void> pause();

  Future<void> play();

  /// Loads [episode] and starts playing it. The episode it replaces, unless
  /// finished, goes first in the queue; [episode] leaves the queue.
  Future<void> playEpisode(Episode episode, Podcast podcast);

  /// Plays the queued episode at [index] now; the episode it replaces goes
  /// first in the queue (unless it was finished), to resume after.
  Future<void> playFromQueue(int index);

  /// Puts the episode first in the queue; with nothing in the player,
  /// plays it instead.
  Future<void> playNext(Episode episode, Podcast podcast);

  Future<void> removeFromQueue(int index);

  /// Sends the volume keys and panel to [remote], a Cast speaker. Null: back to
  /// the phone.
  void routeVolumeTo(RemoteVolume? remote);

  Future<void> seek(Duration position);

  /// Seeks relative to the current position, clamped to the episode.
  Future<void> seekBy(Duration offset);

  /// The gain boost in dB (see `boostLevels`), kept for the podcast
  /// playing.
  Future<void> setBoost(int db);

  /// Pauses after [duration] of listening.
  void setSleepTimer(Duration duration);

  /// Pauses when the current episode ends (and doesn't start the next).
  void setSleepTimerToEndOfEpisode();

  /// The speed, kept for the podcast playing.
  Future<void> setSpeed(double speed);

  /// Plays the first queued episode now.
  Future<void> skipToNext();

  Future<void> stop();
}

/// A volume that isn't the phone's: a Cast speaker's, from 0 to 1.
abstract interface class RemoteVolume implements Listenable {
  /// Null while unknown.
  double? get volume;
  Future<void> setVolume(double volume);
}

enum PlayerPhase { idle, loading, ready, completed }

/// The episode loaded in the player, with the show it belongs to.
@immutable
class NowPlaying {
  const NowPlaying({required this.episode, required this.podcast});

  final Episode episode;
  final Podcast podcast;

  Uri? get artworkUrl => episode.imageUrl ?? podcast.artworkUrl;

  @override
  int get hashCode => Object.hash(episode, podcast);

  @override
  bool operator ==(Object other) =>
      other is NowPlaying &&
      other.episode == episode &&
      other.podcast == podcast;
}

/// Player state that changes on events, not on every position tick.
@immutable
class PlaybackStatus {
  const PlaybackStatus({
    this.bufferedPosition = Duration.zero,
    this.duration,
    this.error,
    this.phase = PlayerPhase.idle,
    this.playing = false,
    this.speed = 1.0,
  });

  final Duration bufferedPosition;
  final Duration? duration;

  /// Set when the current episode could not be played.
  final String? error;

  final PlayerPhase phase;
  final bool playing;
  final double speed;

  @override
  int get hashCode =>
      Object.hash(playing, phase, duration, bufferedPosition, speed, error);

  bool get isLoading => phase == PlayerPhase.loading;

  PlaybackStatus copyWith({
    Duration? bufferedPosition,
    bool clearError = false,
    Duration? duration,
    String? error,
    PlayerPhase? phase,
    bool? playing,
    double? speed,
  }) => PlaybackStatus(
    bufferedPosition: bufferedPosition ?? this.bufferedPosition,
    duration: duration ?? this.duration,
    error: clearError ? null : error ?? this.error,
    phase: phase ?? this.phase,
    playing: playing ?? this.playing,
    speed: speed ?? this.speed,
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
}
