/// Downloading episodes from a podcast page, one or many: see
/// [downloadEpisodes].
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../library/download_plan.dart';
import '../../models/episode.dart';
import '../../models/podcast.dart';
import '../../providers/services.dart';
import '../formatting.dart';

/// Starts downloading [episodes] of [podcast]: the menu's "Download" (one)
/// and the selection's (many) alike. Files on the device, and episodes
/// downloaded or downloading already, are skipped. Asks first only when
/// they would leave little room on the device (see [DownloadPlan]).
///
/// Returns how many downloads started (0 when declined).
Future<int> downloadEpisodes(
  BuildContext context,
  WidgetRef ref,
  Podcast podcast,
  Iterable<Episode> episodes,
) async {
  final downloads = ref.read(downloadsProvider);
  final wanted = [
    for (final episode in episodes)
      if (!episode.audioUrl.isScheme('file'))
        if (downloads.infoFor(podcast, episode) case final info
            when info == null || !(info.isDone || info.isDownloading))
          episode,
  ];
  if (wanted.isEmpty) return 0;

  final plan = DownloadPlan(
    wanted,
    freeBytes: await ref
        .read(storageSpaceProvider)
        .freeBytes(downloads.directory),
  );
  if (plan.needsConfirmation) {
    if (!context.mounted) return 0;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => _LowSpaceDialog(plan: plan),
    );
    if (go != true) return 0;
  }
  for (final episode in wanted) {
    // Each completes when its file is there: the badges show progress.
    unawaited(downloads.download(podcast, episode));
  }
  return wanted.length;
}

class _LowSpaceDialog extends StatelessWidget {
  const _LowSpaceDialog({required this.plan});

  final DownloadPlan plan;

  @override
  Widget build(BuildContext context) {
    final count = plan.episodes.length;
    final what = count == 1 ? 'This episode' : '$count episodes';
    final size = formatBytes(plan.bytes);
    final free = formatBytes(plan.freeBytes!);
    final left = formatBytes(
      (plan.freeBytes! - plan.bytes).clamp(0, plan.freeBytes!),
    );
    return AlertDialog(
      icon: const Icon(Icons.sd_storage_outlined),
      title: Text(plan.fits ? 'Little space left' : 'Not enough space'),
      content: Text(
        plan.fits
            ? '$what: about $size. Only $left would be left on the phone.'
            : '$what: about $size, but only $free is free on the phone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(plan.fits ? 'Download' : 'Download anyway'),
        ),
      ],
    );
  }
}
