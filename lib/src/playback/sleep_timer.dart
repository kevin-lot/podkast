import 'package:flutter/foundation.dart';

/// A running sleep timer.
@immutable
class SleepTimerState {
  const SleepTimerState({
    required this.remaining,
    this.endOfEpisode = false,
    Duration? total,
  }) : total = total ?? remaining;

  /// Listening time left before pausing.
  final Duration remaining;

  /// Pauses when the current episode ends, instead of after a set time.
  final bool endOfEpisode;

  /// The listening time when it was set.
  final Duration total;

  /// From 1 when set to 0 when it pauses; 1 while the length is unknown
  /// (end of an episode of unknown length).
  double get left => total <= Duration.zero
      ? 1
      : (remaining.inMilliseconds / total.inMilliseconds).clamp(0, 1);

  @override
  bool operator ==(Object other) =>
      other is SleepTimerState &&
      other.remaining == remaining &&
      other.endOfEpisode == endOfEpisode &&
      other.total == total;

  @override
  int get hashCode => Object.hash(remaining, endOfEpisode, total);
}

/// Pauses after some listening time. "End of episode" uses the time left.
/// Each [tick] syncs it, so seek and speed changes stay right.
class SleepTimer extends ValueNotifier<SleepTimerState?> {
  SleepTimer() : super(null);

  bool get isActive => value != null;
  bool get isEndOfEpisode => value?.endOfEpisode ?? false;

  void start(Duration duration) => value = SleepTimerState(remaining: duration);

  void startEndOfEpisode(Duration remainingInEpisode) => value =
      SleepTimerState(endOfEpisode: true, remaining: remainingInEpisode);

  void cancel() => value = null;

  /// Counts down [elapsed], or uses [remainingInEpisode] for end of episode.
  /// True when the timer just ran out: time to pause.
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
      endOfEpisode: state.endOfEpisode,
      remaining: remaining,
      total: state.total,
    );
    return false;
  }
}
