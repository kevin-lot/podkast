/// The bar of a podcast's page while episodes are selected: see
/// [SelectionBar].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/episode.dart';
import '../../models/podcast.dart';
import '../../playback/playback.dart' show NowPlaying;
import '../../providers/services.dart';
import 'download_episodes.dart';

/// How many are selected, a cross to stop selecting, and what can be done
/// to the selection: download it (not for files on the device), mark it as
/// played or unplayed. An action ends selecting ([onDone]) and says what
/// was done; more than [askAbove] episodes, it asks first.
class SelectionBar extends ConsumerWidget implements PreferredSizeWidget {
  const SelectionBar({
    super.key,
    required this.selected,
    required this.podcast,
    required this.inOrder,
    required this.onDone,
  });

  final Set<Episode> selected;
  final Podcast podcast;

  /// The episodes as listed: actions go through the selection in this
  /// order.
  final List<Episode> inOrder;
  final VoidCallback onDone;

  /// Selections larger than this ask first.
  static const askAbove = 9;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = podcast.feedUrl.isScheme('file');
    Future<void> run(String what, _Action action) =>
        _run(context, ref, what, action);
    return AppBar(
      leading: IconButton(
        tooltip: 'End selection',
        icon: const Icon(Icons.close),
        onPressed: onDone,
      ),
      title: Text('${selected.length} selected'),
      actions: [
        if (!local)
          IconButton(
            tooltip: 'Download',
            icon: const Icon(Icons.download),
            onPressed: () => run('Download', _download),
          ),
        IconButton(
          tooltip: 'Mark as played',
          icon: const Icon(Icons.done_all),
          onPressed: () => run('Mark as played', _markPlayed),
        ),
        IconButton(
          tooltip: 'Mark as unplayed',
          icon: const Icon(Icons.remove_done),
          onPressed: () => run('Mark as unplayed', _markUnplayed),
        ),
      ],
    );
  }

  /// Runs [action] ([what] it does, for the question), then ends selecting
  /// and says what was done.
  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    String what,
    _Action action,
  ) async {
    final episodes = [
      for (final e in inOrder)
        if (selected.contains(e)) e,
    ];
    if (episodes.length > askAbove &&
        !await _confirm(context, what, episodes.length)) {
      return; // Declined: the selection stays, to change it.
    }
    if (!context.mounted) return;
    final message = await action(context, ref, episodes);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    onDone();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static Future<bool> _confirm(
    BuildContext context,
    String what,
    int count,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.checklist),
          title: Text('$what $count episodes?'),
          content: const Text('This applies to every selected episode.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(what),
            ),
          ],
        ),
      ) ??
      false;

  Future<String> _download(
    BuildContext context,
    WidgetRef ref,
    List<Episode> episodes,
  ) async {
    final started = await downloadEpisodes(context, ref, podcast, episodes);
    return switch (started) {
      0 => 'Nothing to download',
      1 => 'Downloading 1 episode',
      _ => 'Downloading $started episodes',
    };
  }

  Future<String> _markPlayed(
    BuildContext context,
    WidgetRef ref,
    List<Episode> episodes,
  ) async {
    final playback = ref.read(playbackProvider);
    final inPlayer = playback.nowPlaying.value;
    bool playing(Episode e) =>
        inPlayer == NowPlaying(episode: e, podcast: podcast);
    // All at once: hundreds one by one kept the app busy for long.
    await ref
        .read(historyProvider)
        .markAllPlayed(podcast, episodes.where((e) => !playing(e)));
    // The episode in the player leaves it.
    if (episodes.any(playing)) {
      await playback.markPlayed(inPlayer!.episode, podcast);
    }
    return '${_count(episodes.length)} marked as played';
  }

  Future<String> _markUnplayed(
    BuildContext context,
    WidgetRef ref,
    List<Episode> episodes,
  ) async {
    await ref.read(historyProvider).markAllUnplayed(podcast, episodes);
    return '${_count(episodes.length)} marked as unplayed';
  }

  static String _count(int episodes) =>
      episodes == 1 ? '1 episode' : '$episodes episodes';
}

typedef _Action = Future<String> Function(
  BuildContext context,
  WidgetRef ref,
  List<Episode> episodes,
);
