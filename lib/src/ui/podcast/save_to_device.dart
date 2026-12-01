/// Saving a whole podcast into the device folder, from its page: see
/// [saveToDevice] and [ArchiveBanner].
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../library/download_plan.dart';
import '../../library/podcast_archive.dart';
import '../../local/local_library.dart';
import '../../models/episode.dart';
import '../../models/podcast.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../formatting.dart';
import '../library_screen.dart' show folderName;

/// Saving a podcast is for the computer only: a phone hasn't the room for
/// whole podcasts (the files are moved to where they're kept by hand).
bool get canSaveToFolder => defaultTargetPlatform == TargetPlatform.linux;

/// The page's "Save to computer": after a confirmation (episodes, size, where,
/// and a warning when space runs short), copies every episode of [podcast]
/// not in the device folder yet into it (see [PodcastArchive]), then
/// rescans the folder, where it now shows as a podcast of its own.
Future<void> saveToDevice(
  BuildContext context,
  WidgetRef ref,
  Podcast podcast,
  List<Episode> episodes,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final library = ref.read(localLibraryProvider);
  if (library.access != LocalAccess.granted) await library.requestAccess();
  final root = library.folder;
  if (library.access != LocalAccess.granted || root == null) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Allow access to audio files to save to the device.'),
      ),
    );
    return;
  }
  final where =
      '${folderName(root)}/${PodcastArchive.safeFileName(podcast.title)}';
  final missing = PodcastArchive.missing(root, podcast, episodes);
  if (missing.isEmpty) {
    messenger.showSnackBar(
      SnackBar(content: Text('Every episode is already in $where.')),
    );
    return;
  }

  final plan = DownloadPlan(
    missing,
    freeBytes: await ref.read(storageSpaceProvider).freeBytes(root),
  );
  if (!context.mounted) return;
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => _ConfirmDialog(
      plan: plan,
      where: where,
      already: episodes.length - missing.length,
    ),
  );
  if (go != true) return;

  final job = await ref
      .read(archiveProvider)
      .save(podcast, episodes, root: root);
  unawaited(library.rescan());
  messenger.showSnackBar(SnackBar(content: Text(_outcome(job, where))));
}

String _outcome(ArchiveJob job, String where) {
  final saved = _episodes(job.saved);
  if (job.cancelled) return 'Stopped: $saved saved to $where.';
  if (job.limited > 0) {
    return '$saved saved to $where, ${job.failed} failed: the server limits '
        'downloads, save again later to get them.';
  }
  if (job.failed > 0) {
    return '$saved saved to $where, ${job.failed} failed: '
        'save again to retry them.';
  }
  return '$saved saved to $where.';
}

String _episodes(int n) => n == 1 ? '1 episode' : '$n episodes';

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.plan,
    required this.where,
    required this.already,
  });

  final DownloadPlan plan;
  final String where;

  /// Episodes in the folder already, skipped.
  final int already;

  @override
  Widget build(BuildContext context) {
    final free = plan.freeBytes;
    final space = switch (free) {
      _ when !plan.fits => ' Only ${formatBytes(free!)} is free on the phone.',
      _ when plan.needsConfirmation =>
        ' Only ${formatBytes(free! - plan.bytes)} would be left on the phone.',
      _ => '',
    };
    final skipped = already == 0 ? '' : ' $already already there.';
    return AlertDialog(
      icon: const Icon(Icons.save_alt),
      title: const Text('Save to computer'),
      content: Text(
        '${_episodes(plan.episodes.length)}, about '
        '${formatBytes(plan.bytes)}, into $where.$skipped$space',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(plan.fits ? 'Save' : 'Save anyway'),
        ),
      ],
    );
  }
}

/// On the podcast's page while it's being saved: how far, and Stop.
class ArchiveBanner extends ConsumerWidget {
  const ArchiveBanner({super.key, required this.podcast});

  final Podcast podcast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(archiveProgressProvider(podcast));
    if (progress == null) return const SizedBox.shrink();
    final (:total, :handled, :waitingUntil) = progress;
    final waiting = switch (waitingUntil) {
      final until? =>
        ' · server busy, next try at '
            '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(until))}',
      null => '',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text('Saving to computer · $handled / $total$waiting'),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: total == 0 ? null : handled / total,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => ref.read(archiveProvider).cancel(podcast),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
  }
}
