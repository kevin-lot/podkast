/// The player's errors, shown in the player: see [PlaybackErrors].
library;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'playback.dart';

/// Shows the player's errors ([fail]) and stops trying to play.
mixin PlaybackErrors on BaseAudioHandler {
  /// The episode in the player, if any.
  @protected
  NowPlaying? get inPlayer;

  /// Shows [message] as the player's error and stops trying to play.
  @protected
  void fail(String message);

  /// An error while playing (since just_audio 0.10, not a
  /// playbackEventStream error) stops the native player, while it still
  /// says "playing": it shows, and Play loads the episode again.
  @protected
  void onPlaybackError(PlayerException error) {
    if (inPlayer == null) return;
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
