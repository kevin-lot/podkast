import 'package:flutter/foundation.dart';

/// Pauses after some listening time. "End of episode" uses the time left.
/// Each [tick] syncs it, so seek and speed changes stay right.
class SleepTimer extends ValueNotifier<SleepTimerState?> {
  SleepTimer() : super(null);

  bool get isActive => value != null;
  bool get isEndOfEpisode => value?.endOfEpisode ?? false;

  void cancel() => value = null;

  void start(Duration duration) => value = SleepTimerState(remaining: duration);

  void startEndOfEpisode(Duration remainingInEpisode) => value =
      SleepTimerState(endOfEpisode: true, remaining: remainingInEpisode);

  /// Counts down [elapsed], or uses [remainingInEpisode] for end of episode.
  /// True when the timer just ran out: time to pause.
  bool tick(Duration elapsed, {Duration? remainingInEpisode}) {
    final state = value;
    if (state == null) return false;
    final remaining = state.endOfEpisode
        ? remainingInEpisode
        : state.remaining - elapsed;
    // Unknown length: wait for the episode to end instead.
    if (remaining == null) return false;
    if (remaining <= Duration.zero) {
      value = null;
      return true;
    }
    value = SleepTimerState(
      endOfEpisode: state.endOfEpisode,
      remaining: remaining,
    );
    return false;
  }
}

/// A running sleep timer.
@immutable
class SleepTimerState {
  const SleepTimerState({required this.remaining, this.endOfEpisode = false});

  /// Pauses when the current episode ends, instead of after a set time.
  final bool endOfEpisode;

  /// Listening time left before pausing.
  final Duration remaining;

  @override
  int get hashCode => Object.hash(remaining, endOfEpisode);

  @override
  bool operator ==(Object other) =>
      other is SleepTimerState &&
      other.remaining == remaining &&
      other.endOfEpisode == endOfEpisode;
}
