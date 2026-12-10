/// The system's volume controls sent to a remote speaker: see
/// [RemoteVolumeRouting].
library;

import 'package:audio_service/audio_service.dart';

import 'playback.dart';

/// Routes the volume keys and panel to a [RemoteVolume] while one is set.
/// Android then shows and changes that volume, not the phone's.
mixin RemoteVolumeRouting on BaseAudioHandler {
  /// Steps of the system volume panel's slider for a remote volume.
  static const _remoteSteps = 20;

  /// The volume the system controls: the phone's, or [_remote]'s.
  RemoteVolume? _remote;

  int? _remoteStep;

  /// Whether a remote speaker plays (its volume is the system's).
  bool get playsRemotely => _remote != null;

  /// The phone's volume keys.
  @override
  Future<void> androidAdjustRemoteVolume(
    AndroidVolumeDirection direction,
  ) async {
    final remote = _remote;
    if (remote == null) return;
    final step = (_remoteStep ?? 0) + direction.index;
    await remote.setVolume(step.clamp(0, _remoteSteps) / _remoteSteps);
  }

  /// The system volume panel's slider.
  @override
  Future<void> androidSetRemoteVolume(int volumeIndex) async =>
      _remote?.setVolume(volumeIndex / _remoteSteps);

  /// See `Playback.routeVolumeTo`.
  void routeVolumeTo(RemoteVolume? remote) {
    if (identical(remote, _remote)) return;
    _remote?.removeListener(_publishRemoteVolume);
    _remote = remote;
    _remoteStep = null;
    if (remote == null) {
      androidPlaybackInfo.add(LocalAndroidPlaybackInfo());
      return;
    }
    remote.addListener(_publishRemoteVolume);
    _publishRemoteVolume();
  }

  /// Tells the system the remote volume, when its step changed.
  void _publishRemoteVolume() {
    final step = ((_remote?.volume ?? 0.5) * _remoteSteps).round();
    if (step == _remoteStep) return;
    _remoteStep = step;
    androidPlaybackInfo.add(
      RemoteAndroidPlaybackInfo(
        maxVolume: _remoteSteps,
        volume: step,
        volumeControlType: AndroidVolumeControlType.absolute,
      ),
    );
  }
}
