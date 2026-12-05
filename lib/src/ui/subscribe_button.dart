import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../library/downloads.dart';
import '../models/podcast.dart';
import '../providers/services.dart';
import '../providers/state.dart';
import 'formatting.dart';

/// Subscribes to a podcast, or unsubscribes after confirmation. Shown on a
/// podcast's page only.
class SubscribeButton extends ConsumerWidget {
  const SubscribeButton({super.key, required this.podcast});

  final Podcast podcast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subscriptions = ref.watch(subscriptionsProvider);
    final downloads = ref.watch(downloadsProvider);
    final subscribed = ref.watch(isSubscribedProvider(podcast.feedUrl));

    Future<void> toggle() async {
      if (!subscribed) return subscriptions.subscribe(podcast);
      // Unsubscribing deletes the podcast's downloads: confirm first,
      // but only when there is something to lose.
      final downloaded = downloads.forPodcast(podcast.feedUrl);
      if (downloaded.isNotEmpty &&
          !await confirmUnsubscribe(context, podcast, downloaded)) {
        return;
      }
      await downloads.deleteAllFor(podcast.feedUrl);
      await subscriptions.unsubscribe(podcast.feedUrl);
    }

    return subscribed
        ? OutlinedButton.icon(
            icon: const Icon(Icons.check),
            label: const Text('Subscribed'),
            onPressed: toggle,
          )
        : FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Subscribe'),
            onPressed: toggle,
          );
  }
}

/// Asks before unsubscribing from a podcast that has [downloaded] episodes,
/// which will be deleted.
Future<bool> confirmUnsubscribe(
  BuildContext context,
  Podcast podcast,
  List<DownloadInfo> downloaded,
) async {
  final count = downloaded.length;
  final bytes = downloaded
      .where((d) => d.isDone)
      .fold(0, (sum, d) => sum + (d.totalBytes ?? d.receivedBytes));
  final confirmed = await showDialog<bool>(
    builder: (context) => AlertDialog(
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Unsubscribe and delete'),
        ),
      ],
      content: Text(
        'Its $count downloaded episode${count == 1 ? '' : 's'} '
        '(${formatBytes(bytes)}) will be deleted from this device.',
      ),
      title: Text('Unsubscribe from ${podcast.title}?'),
    ),
    context: context,
  );
  return confirmed ?? false;
}
