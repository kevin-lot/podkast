/// The just_audio player, as the app sets it up.
library;

import 'package:just_audio/just_audio.dart';

import '../data/podcast_index_client.dart' show PodcastIndexClient;

/// Skip intervals, shared by the in-app controls and the system ones.
const rewindInterval = Duration(seconds: 10);
const fastForwardInterval = Duration(seconds: 10);

/// Creates the app's [AudioPlayer].
///
/// Every audio request identifies the app with its User-Agent, so podcast
/// hosts can attribute downloads to Podkast in their statistics. Headers go
/// straight to the native player (ExoPlayer on Android, mpv on Linux)
/// instead of just_audio's default local HTTP proxy, which would sit between
/// the player and the host for every request.
AudioPlayer createAudioPlayer({
  bool handleInterruptions = true,
  bool handleAudioSessionActivation = true,
}) => AudioPlayer(
  userAgent: PodcastIndexClient.userAgent,
  useProxyForRequestHeaders: false,
  handleInterruptions: handleInterruptions,
  handleAudioSessionActivation: handleAudioSessionActivation,
);
