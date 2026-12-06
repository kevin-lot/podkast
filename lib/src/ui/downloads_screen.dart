import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/database.dart' show DownloadStatus;
import '../library/downloads.dart';
import '../providers/services.dart';
import '../providers/state.dart';
import 'artwork.dart';
import 'formatting.dart';
import 'player/player_screen.dart';

/// Every downloaded episode in one place, to play or free up space.
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const DownloadsScreen());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(downloadsProvider);
    final (all: items, :bytesOnDisk) = ref.watch(downloadListProvider);
    // No compact player, as in the settings it comes from: a tap on an
    // episode opens the full player.
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (items.isNotEmpty)
            TextButton(
              onPressed: () => _deleteAll(context, downloads),
              child: const Text('Delete all'),
            ),
        ],
        title: const Text('Downloads'),
      ),
      body: items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No downloads.\n\nDownload episodes from a subscribed '
                  'podcast’s menu (⋮) to listen without network.',
                  textAlign: .center,
                ),
              ),
            )
          : ListView.builder(
              itemBuilder: (context, index) {
                if (index == 0) {
                  return ListTile(
                    title: Text(
                      '${items.length} episode'
                      '${items.length == 1 ? '' : 's'} · '
                      '${formatBytes(bytesOnDisk)} on '
                      'this device',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  );
                }
                return _DownloadTile(
                  downloads: downloads,
                  info: items[index - 1],
                );
              },
              itemCount: items.length + 1,
            ),
    );
  }

  Future<void> _deleteAll(
    BuildContext context,
    DownloadManager downloads,
  ) async {
    final items = downloads.all;
    final confirmed = await showDialog<bool>(
      builder: (context) => AlertDialog(
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete all'),
          ),
        ],
        content: Text(
          '${items.length} episode${items.length == 1 ? '' : 's'}, '
          '${formatBytes(downloads.totalBytesOnDisk)}.',
        ),
        title: const Text('Delete all downloads?'),
      ),
      context: context,
    );
    if (confirmed ?? false) {
      for (final item in items) {
        await downloads.delete(item.podcast, item.episode);
      }
    }
  }
}

class _DownloadTile extends ConsumerWidget {
  const _DownloadTile({required this.downloads, required this.info});

  final DownloadManager downloads;
  final DownloadInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final DownloadInfo(:podcast, :episode) = info;
    final detail = switch (info.status) {
      DownloadStatus.done => formatBytes(info.totalBytes ?? info.receivedBytes),
      DownloadStatus.downloading => switch (info.progress) {
        final p? => 'Downloading · ${(p * 100).round()} %',
        null => 'Downloading',
      },
      DownloadStatus.failed => 'Download failed',
    };

    return ListTile(
      leading: Artwork(size: 48, url: episode.imageUrl ?? podcast.artworkUrl),
      onTap: info.isDone
          ? () {
              playback.playEpisode(episode, podcast);
              Navigator.of(context).push(PlayerScreen.route(context));
            }
          : null,
      subtitle: Text(
        '${podcast.title} · $detail',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: info.status == DownloadStatus.failed
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
      title: Text(episode.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        icon: Icon(
          info.isDownloading ? Icons.cancel_outlined : Icons.delete_outline,
        ),
        onPressed: () => downloads.delete(podcast, episode),
        tooltip: info.isDownloading ? 'Cancel download' : 'Delete download',
      ),
    );
  }
}
