/// What the system shows of the episode playing.
library;

import 'package:audio_service/audio_service.dart';

import 'playback.dart';

/// The metadata shown on the lock screen and in the media notification.
MediaItem mediaItemFor(NowPlaying nowPlaying) {
  final NowPlaying(:episode, :podcast) = nowPlaying;

  return MediaItem(
    id: episode.audioUrl.toString(),
    title: episode.title,
    album: podcast.title,
    artist: podcast.author ?? podcast.title,
    duration: episode.duration,
    artUri: nowPlaying.artworkUrl,
    extras: {'guid': episode.guid},
  );
}
