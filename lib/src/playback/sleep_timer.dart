import 'package:flutter/foundation.dart';

/// A running sleep timer.
@immutable
class SleepTimerState {
  const SleepTimerState({required this.remaining, this.endOfEpisode = false});

  /// Listening time left before pausing.
  final Duration remaining;

  /// Pauses when the current episode ends, instead of after a set time.
  final bool endOfEpisode;

  @override
  bool operator ==(Object other) =>
      other is SleepTimerState &&
      other.remaining == remaining &&
      other.endOfEpisode == endOfEpisode;

  @override
  int get hashCode => Object.hash(remaining, endOfEpisode);
}

/// Pauses playback after some listening time.
///
/// "End of episode" is the same countdown, set to the listening time left in
/// the episode: [tick] re-syncs it from the player on every call, so seeking
/// or changing speed keeps it right. Time only runs while playing.
class SleepTimer extends ValueNotifier<SleepTimerState?> {
  SleepTimer() : super(null);

  bool get isActive => value != null;
  bool get isEndOfEpisode => value?.endOfEpisode ?? false;

  void start(Duration duration) => value = SleepTimerState(remaining: duration);

  void startEndOfEpisode(Duration remainingInEpisode) => value =
      SleepTimerState(remaining: remainingInEpisode, endOfEpisode: true);

  void cancel() => value = null;

  /// Counts down [elapsed] listening time; for end of episode, uses
  /// [remainingInEpisode] when known. Returns true when the timer just ran
  /// out (and is cleared): time to pause.
  bool tick(Duration elapsed, {Duration? remainingInEpisode}) {
    final state = value;
    if (state == null) return false;
    final Duration remaining;
    if (state.endOfEpisode) {
      // Unknown length: wait for the episode to end instead.
      if (remainingInEpisode == null) return false;
      remaining = remainingInEpisode;
    } else {
      remaining = state.remaining - elapsed;
    }
    if (remaining <= Duration.zero) {
      value = null;
      return true;
    }
    value = SleepTimerState(
      remaining: remaining,
      endOfEpisode: state.endOfEpisode,
    );
    return false;
  }
}
