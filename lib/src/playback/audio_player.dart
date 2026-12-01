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
  AudioPipeline? pipeline,
}) => AudioPlayer(
  userAgent: PodcastIndexClient.userAgent,
  useProxyForRequestHeaders: false,
  handleInterruptions: handleInterruptions,
  handleAudioSessionActivation: handleAudioSessionActivation,
  audioPipeline: pipeline,
);

/// Makes a quiet podcast louder: a gain in dB, beyond the phone's volume.
/// Loud passages may then clip.
abstract interface class LoudnessBoost {
  /// 0: off.
  Future<void> setGain(int db);
}

/// Android's loudness enhancer, an effect on the player's audio session:
/// pass [pipeline] to [createAudioPlayer].
class AndroidLoudnessBoost implements LoudnessBoost {
  final _enhancer = AndroidLoudnessEnhancer();

  AudioPipeline get pipeline => AudioPipeline(androidAudioEffects: [_enhancer]);

  @override
  Future<void> setGain(int db) async {
    await _enhancer.setTargetGain(db.toDouble());
    await _enhancer.setEnabled(db > 0);
  }
}

/// Where there's no enhancer (Linux, tests).
class NoLoudnessBoost implements LoudnessBoost {
  const NoLoudnessBoost();

  @override
  Future<void> setGain(int db) async {}
}
