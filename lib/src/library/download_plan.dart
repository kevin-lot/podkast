/// Before downloading episodes: their size against the room left. See
/// [DownloadPlan].
library;

import '../models/episode.dart';

/// Episodes about to be downloaded, their estimated size, and whether to
/// ask first: when they'd leave less than [reserve] free (or don't fit at
/// all). One episode or many: the same rule.
class DownloadPlan {
  DownloadPlan(this.episodes, {required this.freeBytes})
    : bytes = episodes.fold(0, (sum, e) => sum + estimatedBytes(e));

  final List<Episode> episodes;

  /// Estimated total, see [estimatedBytes].
  final int bytes;

  /// Free on the device, null when unknown (then nothing is asked).
  final int? freeBytes;

  /// Room to keep free for the phone itself.
  static const reserve = 1024 * 1024 * 1024;

  /// The feed's size when it gives one, else from the duration at
  /// 128 kbit/s (podcasts are mostly 64 to 128), else 50 MB.
  static int estimatedBytes(Episode episode) {
    if (episode.sizeInBytes case final size? when size > 0) return size;
    if (episode.duration case final duration?) {
      return duration.inSeconds * 128000 ~/ 8;
    }
    return 50 * 1000 * 1000;
  }

  /// Leaves less than [reserve] free.
  bool get needsConfirmation => switch (freeBytes) {
    null => false,
    final free => bytes > free - reserve,
  };

  /// Fits in the free space, reserve aside.
  bool get fits => switch (freeBytes) {
    null => true,
    final free => bytes <= free,
  };
}
