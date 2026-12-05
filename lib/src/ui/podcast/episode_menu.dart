/// An episode’s ⋮ menu: queue, played state, download.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../db/database.dart' show DownloadStatus;
import '../../library/downloads.dart';
import '../../models/episode.dart';
import '../../models/podcast.dart';
import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../queue_flight.dart';
import 'download_episodes.dart';

enum _EpisodeAction {
  playNext,
  removeFromQueue,
  markPlayed,
  markUnplayed,
  download,
  cancelDownload,
  delete,
}

/// Queue and download actions for one episode.
class EpisodeMenu extends ConsumerWidget {
  const EpisodeMenu({
    super.key,
    required this.episode,
    required this.podcast,
    required this.download,
    required this.canDownload,
  });

  final Episode episode;
  final Podcast podcast;
  final DownloadInfo? download;
  final bool canDownload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final downloads = ref.watch(downloadsProvider);
    final status = download?.status;
    // When the menu opens: the queue may have changed since this built.
    bool isQueued() => playback.upNext.value.contains(
      NowPlaying(episode: episode, podcast: podcast),
    );

    return PopupMenuButton<_EpisodeAction>(
      tooltip: 'More',
      onSelected: (action) => switch (action) {
        // It flies to the compact player: where it went.
        _EpisodeAction.playNext => () {
          flyToPlayer(context, episode.imageUrl ?? podcast.artworkUrl);
          return playback.playNext(episode, podcast);
        }(),
        // The episode in the player leaves it.
        _EpisodeAction.markPlayed => playback.markPlayed(episode, podcast),
        _EpisodeAction.markUnplayed => playback.history.markUnplayed(
          podcast,
          episode,
        ),
        _EpisodeAction.removeFromQueue => playback.removeFromQueue(
          playback.upNext.value.indexOf(
            NowPlaying(episode: episode, podcast: podcast),
          ),
        ),
        // The same path as downloading a selection: space checked first.
        _EpisodeAction.download => downloadEpisodes(context, ref, podcast, [
          episode,
        ]),
        _EpisodeAction.cancelDownload => downloads.cancel(podcast, episode),
        _EpisodeAction.delete => downloads.delete(podcast, episode),
      },
      itemBuilder: (_) => [
        // Either one: a queued episode is taken out (its place is set in Up
        // next), another one is put first. None for the episode in the
        // player: it's already playing.
        if (isQueued())
          const PopupMenuItem(
            value: _EpisodeAction.removeFromQueue,
            child: ListTile(
              leading: Icon(Icons.playlist_remove),
              title: Text('Remove from queue'),
            ),
          ),
        if (!isQueued() && playback.nowPlaying.value?.episode != episode)
          const PopupMenuItem(
            value: _EpisodeAction.playNext,
            child: ListTile(
              leading: Icon(Icons.playlist_play),
              title: Text('Play next'),
            ),
          ),
        if (playback.history.progressOf(podcast, episode)?.isFinished ?? false)
          const PopupMenuItem(
            value: _EpisodeAction.markUnplayed,
            child: ListTile(
              leading: Icon(Icons.remove_done),
              title: Text('Mark as unplayed'),
            ),
          )
        else
          const PopupMenuItem(
            value: _EpisodeAction.markPlayed,
            child: ListTile(
              leading: Icon(Icons.done_all),
              title: Text('Mark as played'),
            ),
          ),
        if (canDownload)
          switch (status) {
            null => const PopupMenuItem(
              value: _EpisodeAction.download,
              child: ListTile(
                leading: Icon(Icons.download),
                title: Text('Download'),
              ),
            ),
            DownloadStatus.failed => const PopupMenuItem(
              value: _EpisodeAction.download,
              child: ListTile(
                leading: Icon(Icons.refresh),
                title: Text('Retry download'),
              ),
            ),
            DownloadStatus.downloading => const PopupMenuItem(
              value: _EpisodeAction.cancelDownload,
              child: ListTile(
                leading: Icon(Icons.cancel_outlined),
                title: Text('Cancel download'),
              ),
            ),
            DownloadStatus.done => const PopupMenuItem(
              value: _EpisodeAction.delete,
              child: ListTile(
                leading: Icon(Icons.delete_outline),
                title: Text('Remove download'),
              ),
            ),
          },
      ],
    );
  }
}
