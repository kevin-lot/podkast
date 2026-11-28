/// Google Cast through the official SDK: see [GoogleCaster].
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_chrome_cast/flutter_chrome_cast.dart';

import '../playback/playback.dart';
import 'caster.dart';

/// Google Cast through the official SDK (Android only).
class GoogleCaster extends Caster {
  GoogleCaster._();

  /// Android only: elsewhere the plugin falls back to its iOS code, which
  /// would fail.
  static Caster create() => Platform.isAndroid ? GoogleCaster._() : NoCaster();

  final _subscriptions = <StreamSubscription<Object?>>[];
  List<CastTarget> _targets = const [];
  final Map<String, GoogleCastDevice> _devices = {};
  CastTarget? _castingTo;
  CastTarget? _pending;
  NowPlaying? _item;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration? _duration;
  double? _volume;

  /// Right after a load, speakers report position 0 for a moment: not
  /// where the episode is when it was started further in.
  DateTime _ignoreZeroUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  bool get isSupported => true;
  @override
  List<CastTarget> get targets => _targets;
  @override
  CastTarget? get castingTo => _castingTo;
  @override
  bool get isConnecting => _pending != null;
  @override
  bool get isPlaying => _playing;
  @override
  Duration get position => _position;
  @override
  Duration? get duration => _duration;
  @override
  NowPlaying? get item => _castingTo == null ? null : _item;
  @override
  double? get volume => _volume;

  @override
  Future<void> setVolume(double volume) async {
    GoogleCastSessionManager.instance.setDeviceVolume(volume.clamp(0, 1));
    _volume = volume.clamp(0, 1);
    notifyListeners();
  }

  /// Sets up the SDK with the default media receiver.
  Future<void> init() async {
    await GoogleCastContext.instance.setSharedInstanceWithOptions(
      GoogleCastOptionsAndroid(
        appId: GoogleCastDiscoveryCriteria.kDefaultApplicationId,
        stopCastingOnAppTerminated: true,
      ),
    );
    _subscriptions
      ..add(
        GoogleCastDiscoveryManager.instance.devicesStream.listen((devices) {
          // Kept after discovery stops (which reports no devices): the
          // picked speaker must still be known when casting starts.
          _devices.addEntries(devices.map((d) => MapEntry(d.deviceID, d)));
          _targets = [
            for (final d in devices)
              CastTarget(
                id: d.deviceID,
                name: d.friendlyName,
                model: d.modelName,
              ),
          ];
          notifyListeners();
        }),
      )
      ..add(
        GoogleCastSessionManager.instance.currentSessionStream.listen((s) {
          _volume = s?.currentDeviceVolume ?? _volume;
          if (s == null && _castingTo != null) {
            _castingTo = null; // Ended from the speaker or another phone.
          }
          notifyListeners();
        }),
      )
      ..add(
        GoogleCastRemoteMediaClient.instance.mediaStatusStream.listen((s) {
          _playing =
              s?.playerState == CastMediaPlayerState.playing ||
              s?.playerState == CastMediaPlayerState.buffering;
          _duration = s?.mediaInformation?.duration ?? _duration;
          debugPrint('Cast status: ${s?.playerState} ${s?.idleReason}');
          if (s?.playerState == CastMediaPlayerState.idle &&
              s?.idleReason == GoogleCastMediaIdleReason.finished) {
            if (item case final ended?) {
              // Once: the next load replaces it.
              _item = null;
              reportFinished(ended);
            }
          }
          notifyListeners();
        }),
      )
      ..add(
        GoogleCastRemoteMediaClient.instance.playerPositionStream.listen((p) {
          if (p == Duration.zero && DateTime.now().isBefore(_ignoreZeroUntil)) {
            return;
          }
          _position = p;
          notifyListeners();
        }),
      );
  }

  @override
  Future<void> startDiscovery() =>
      GoogleCastDiscoveryManager.instance.startDiscovery();

  @override
  Future<void> stopDiscovery() =>
      GoogleCastDiscoveryManager.instance.stopDiscovery();

  @override
  Future<void> cast(CastTarget target, NowPlaying item, Duration from) async {
    final device = _devices[target.id];
    if (device == null) throw StateError('Unknown speaker ${target.name}');
    if (!canCast(item)) {
      throw ArgumentError('Not castable: a file on the phone');
    }
    _pending = target;
    notifyListeners();
    try {
      final sessions = GoogleCastSessionManager.instance;
      if (sessions.connectionState != GoogleCastConnectState.connected) {
        await sessions.startSessionWithDevice(device);
        // The session is reported while still connecting; a load sent
        // before the receiver app is up is silently dropped by the SDK.
        await sessions.currentSessionStream
            .firstWhere(
              (s) => s?.connectionState == GoogleCastConnectState.connected,
            )
            .timeout(_connectTimeout);
      }
      final media = GoogleCastRemoteMediaClient.instance;
      // The load itself reports nothing: the speaker's first status with
      // media in it confirms it took the episode.
      final loaded = media.mediaStatusStream
          .firstWhere((s) => s?.mediaInformation != null)
          .timeout(_connectTimeout);
      final NowPlaying(:episode, :podcast) = item;
      await media.loadMedia(
        GoogleCastMediaInformationAndroid(
          contentId: episode.audioUrl.toString(),
          contentUrl: episode.audioUrl,
          streamType: CastMediaStreamType.buffered,
          contentType: episode.mimeType ?? 'audio/mpeg',
          duration: episode.duration,
          metadata: GoogleCastGenericMediaMetadata(
            title: episode.title,
            subtitle: podcast.title,
            images: [
              if (item.artworkUrl case final art? when !art.isScheme('file'))
                GoogleCastImage(url: art),
            ],
          ),
        ),
        playPosition: from,
      );
      final status = await loaded;
      _castingTo = target;
      _item = item;
      _position = from;
      _duration = episode.duration;
      if (from > Duration.zero) {
        _ignoreZeroUntil = DateTime.now().add(const Duration(seconds: 10));
      }
      await _ensurePlaying(status, from);
    } catch (_) {
      // Leave the speaker as it was, and say so.
      await GoogleCastSessionManager.instance.endSessionAndStopCasting();
      rethrow;
    } finally {
      _pending = null;
      notifyListeners();
    }
  }

  static const _connectTimeout = Duration(seconds: 20);

  /// (`GoggleCastMediaStatus`: the plugin's own spelling.)
  /// Some receivers load paused, or from the start, whatever the request
  /// said: if it isn't playing shortly after, seek and play again.
  Future<void> _ensurePlaying(
    GoggleCastMediaStatus? status,
    Duration from,
  ) async {
    bool playing(GoggleCastMediaStatus? s) =>
        s?.playerState == CastMediaPlayerState.playing;
    if (playing(status)) return;
    final media = GoogleCastRemoteMediaClient.instance;
    final started = await media.mediaStatusStream
        .firstWhere(playing)
        .timeout(const Duration(seconds: 4), onTimeout: () => null);
    if (started != null) return;
    debugPrint('Cast: not playing after load, seeking to $from and playing');
    if (from > Duration.zero) await seekTo(from);
    await play();
  }

  @override
  Future<void> play() => GoogleCastRemoteMediaClient.instance.play();

  @override
  Future<void> pause() => GoogleCastRemoteMediaClient.instance.pause();

  @override
  Future<void> seekTo(Duration position) => GoogleCastRemoteMediaClient.instance
      .seek(GoogleCastMediaSeekOption(position: position));

  @override
  Future<Duration> stopCasting() async {
    final at = _position;
    await GoogleCastSessionManager.instance.endSessionAndStopCasting();
    _castingTo = null;
    _item = null;
    _playing = false;
    notifyListeners();
    return at;
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }
}
