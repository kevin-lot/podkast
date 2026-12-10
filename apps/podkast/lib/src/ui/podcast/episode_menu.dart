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

PopupMenuItem<_EpisodeAction> _item(
  _EpisodeAction action,
  IconData icon,
  String label,
) => PopupMenuItem(
  value: action,
  child: ListTile(leading: Icon(icon), title: Text(label)),
);

/// Queue and download actions for one episode.
class EpisodeMenu extends ConsumerWidget {
  const EpisodeMenu({
    super.key,
    required this.canDownload,
    required this.download,
    required this.episode,
    required this.podcast,
  });

  final bool canDownload;
  final DownloadInfo? download;
  final Episode episode;
  final Podcast podcast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final downloads = ref.watch(downloadsProvider);
    final item = NowPlaying(episode: episode, podcast: podcast);

    return PopupMenuButton<_EpisodeAction>(
      itemBuilder: (_) {
        // When the menu opens: the queue may have changed since this built.
        final queued = playback.upNext.value.contains(item);
        return [
          // A queued episode is taken out, another is put first.
          // None for the episode in the player: it already plays.
          if (queued)
            _item(
              _EpisodeAction.removeFromQueue,
              Icons.playlist_remove,
              'Remove from queue',
            ),
          if (!queued && playback.nowPlaying.value?.episode != episode)
            _item(_EpisodeAction.playNext, Icons.playlist_play, 'Play next'),
          (playback.history.progressOf(podcast, episode)?.isFinished ?? false)
              ? _item(
                  _EpisodeAction.markUnplayed,
                  Icons.remove_done,
                  'Mark as unplayed',
                )
              : _item(
                  _EpisodeAction.markPlayed,
                  Icons.done_all,
                  'Mark as played',
                ),
          if (canDownload)
            switch (download?.status) {
              null => _item(
                _EpisodeAction.download,
                Icons.download,
                'Download',
              ),
              DownloadStatus.failed => _item(
                _EpisodeAction.download,
                Icons.refresh,
                'Retry download',
              ),
              DownloadStatus.downloading => _item(
                _EpisodeAction.cancelDownload,
                Icons.cancel_outlined,
                'Cancel download',
              ),
              DownloadStatus.done => _item(
                _EpisodeAction.delete,
                Icons.delete_outline,
                'Remove download',
              ),
            },
        ];
      },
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
          playback.upNext.value.indexOf(item),
        ),
        // The same path as downloading a selection: space checked first.
        _EpisodeAction.download => downloadEpisodes(context, ref, podcast, [
          episode,
        ]),
        _EpisodeAction.cancelDownload => downloads.cancel(podcast, episode),
        _EpisodeAction.delete => downloads.delete(podcast, episode),
      },
      tooltip: 'More',
    );
  }
}

enum _EpisodeAction {
  playNext,
  removeFromQueue,
  markPlayed,
  markUnplayed,
  download,
  cancelDownload,
  delete,
}
