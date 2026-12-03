/// What the player writes in its log, to find why playback stops: see
/// [PlaybackDiagnostics].
library;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'playback.dart';
import 'playback_log.dart';

/// How often the log notes where playback is.
const _tickInterval = Duration(minutes: 1);

/// Writes the player's errors and state into [playbackLog], with the native
/// player's own view ([nativeState]), and shows the errors: [fail].
mixin PlaybackDiagnostics on BaseAudioHandler {
  /// When the log last had a "tick" while playing.
  DateTime _lastTick = DateTime.fromMillisecondsSinceEpoch(0);

  /// The episode in the player, if any.
  @protected
  NowPlaying? get inPlayer;

  /// What the player does, to find why playback stops.
  PlaybackLog get playbackLog;

  /// The player the state is read from.
  AudioPlayer get timedPlayer;

  /// Shows [message] as the player's error and stops trying to play.
  @protected
  void fail(String message);

  /// Notes the native state every minute while playing.
  @protected
  void logTick() {
    final now = DateTime.now();
    if (!timedPlayer.playing || now.difference(_lastTick) < _tickInterval) {
      return;
    }
    _lastTick = now;
    playbackLog.add('tick ${nativeState()}');
  }

  /// The native player's state, as the log shows it: its last reported
  /// position, how long ago, and the buffered part.
  @protected
  String nativeState() {
    final event = timedPlayer.playbackEvent;
    final age = DateTime.now().difference(event.updateTime);
    return '${timedPlayer.processingState.name} '
        'playing=${timedPlayer.playing} '
        'at ${logPosition(timedPlayer.position)} '
        '(reported ${logPosition(event.updatePosition)}, '
        '${age.inSeconds} s ago) '
        'buffered ${logPosition(timedPlayer.bufferedPosition)}';
  }

  /// An error while playing (since just_audio 0.10, not a
  /// playbackEventStream error) stops the native player, while it still
  /// says "playing": it shows, and Play loads the episode again. No retry
  /// of its own: the log keeps the error, to find its cause.
  @protected
  void onPlaybackError(PlayerException error) {
    if (inPlayer == null) return;
    playbackLog.add(
      'playback error ${error.code}: ${error.message}; ${nativeState()}',
    );
    fail('Playback stopped: ${error.message ?? 'error ${error.code}'}');
  }

  /// A load error, or an error of the player's event stream.
  @protected
  void onPlayerError(Object error, [StackTrace? _]) => fail(
    error is PlayerException
        ? error.message ?? 'Playback failed'
        : 'Playback failed',
  );
}
