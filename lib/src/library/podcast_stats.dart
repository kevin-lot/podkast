/// A podcast's listening summary, as numbers: see [PodcastStats].
library;

import 'package:flutter/foundation.dart';

/// What a podcast's tile tells: episodes started and not finished,
/// episodes not finished at all (started included), and new episodes
/// (arrived since its page was last open, not started).
typedef ListeningCounts = ({int started, int unplayed, int fresh});

/// Counts over a podcast's episodes and its listening history.
///
/// Computed by the database, for online podcasts and the device folder
/// alike: `StoredFeeds.watchStats`.
@immutable
class PodcastStats {
  const PodcastStats({
    required this.total,
    required this.played,
    required this.started,
    required this.left,
    required this.leftIsPartial,
    required this.downloaded,
    required this.cadence,
    required this.firstPublished,
  });

  final int total;
  final int played;

  /// Started, not finished.
  final int started;

  /// Listening time left over the unplayed episodes.
  final Duration left;

  /// Some episodes have no known duration: [left] is a lower bound.
  final bool leftIsPartial;
  final int downloaded;

  /// Typical time between two episodes, when there are enough dates.
  final Duration? cadence;
  final DateTime? firstPublished;

  int get unplayed => total - played;

  @override
  bool operator ==(Object other) =>
      other is PodcastStats &&
      other.total == total &&
      other.played == played &&
      other.started == started &&
      other.left == left &&
      other.leftIsPartial == leftIsPartial &&
      other.downloaded == downloaded &&
      other.cadence == cadence &&
      other.firstPublished == firstPublished;

  @override
  int get hashCode => Object.hash(
    total,
    played,
    started,
    left,
    leftIsPartial,
    downloaded,
    cadence,
    firstPublished,
  );

  @override
  String toString() =>
      'PodcastStats($played/$total played, $started started, $left left'
      '${leftIsPartial ? '+' : ''}, $downloaded offline, every $cadence, '
      'since $firstPublished)';
}
