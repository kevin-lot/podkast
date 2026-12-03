/// The listening progress, saved by the player: see [ProgressTracking].
library;

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/episode.dart';
import '../models/podcast.dart';
import 'listening_history.dart';
import 'playback.dart';

/// How often the position is saved while playing.
const _saveInterval = Duration(seconds: 5);

/// Saves the position of the episode in the player into [history]: when it
/// starts, every 5 s while playing, on demand (pause, seek, switch), and
/// once at its end.
mixin ProgressTracking on BaseAudioHandler {
  DateTime _lastSavedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _completionRecorded = false;

  /// Where progress is kept.
  ListeningHistory get history;

  /// The episode in the player, if any.
  @protected
  NowPlaying? get inPlayer;

  /// The episode's length, while the player doesn't know it yet.
  Duration? get knownDuration;

  /// The player state: progress is saved only while ready, without error.
  ValueListenable<PlaybackStatus> get status;

  /// The player the position is read from.
  AudioPlayer get timedPlayer;

  /// Whether the end of the episode in the player is recorded.
  @protected
  bool get completionRecorded => _completionRecorded;

  /// The episode in the player is not at its end any more: a new episode,
  /// or a seek back after the end.
  @protected
  void clearCompletion() => _completionRecorded = false;

  /// Records [episode] as started at [position]: lists fill their ring from
  /// it at once.
  @protected
  Future<void> recordStart(
    Podcast podcast,
    Episode episode, {
    required Duration position,
  }) async {
    _lastSavedAt = DateTime.now();
    await history.record(
      podcast,
      episode,
      position: position,
      duration: timedPlayer.duration ?? episode.duration,
    );
  }

  /// Saves the position when the last save is 5 s old, while playing.
  @protected
  void saveProgressIfDue() {
    final now = DateTime.now();
    if (!timedPlayer.playing || now.difference(_lastSavedAt) < _saveInterval) {
      return;
    }
    unawaited(saveProgress());
  }

  /// Persists the current episode's position, unless there's nothing
  /// meaningful to save (no episode, failed, still loading, or finished).
  @protected
  Future<void> saveProgress() async {
    final current = inPlayer;
    final status = this.status.value;
    if (current == null ||
        status.error != null ||
        status.phase != PlayerPhase.ready) {
      return;
    }
    _lastSavedAt = DateTime.now();
    await history.record(
      current.podcast,
      current.episode,
      position: timedPlayer.position,
      duration: timedPlayer.duration ?? knownDuration,
    );
  }

  /// Records the episode in the player as played to its end, once.
  @protected
  Future<void> recordCompletion() async {
    final current = inPlayer;
    if (current == null || _completionRecorded) return;
    _completionRecorded = true;
    final duration = timedPlayer.duration ?? knownDuration;
    await history.record(
      current.podcast,
      current.episode,
      position: duration ?? timedPlayer.position,
      duration: duration,
      completed: true,
    );
  }
}
