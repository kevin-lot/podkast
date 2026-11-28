import 'dart:async';

import 'package:flutter/foundation.dart';

import '../playback/playback.dart';

/// A speaker (or TV) that can play an episode: Google Cast devices.
@immutable
class CastTarget {
  const CastTarget({required this.id, required this.name, this.model});

  final String id;
  final String name;
  final String? model;

  @override
  bool operator ==(Object other) => other is CastTarget && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Sends the current episode to a Cast speaker and controls it there.
///
/// The speaker fetches the audio itself, from the podcast's host: only
/// online episodes can be cast (never files on the phone).
abstract class Caster extends ChangeNotifier implements RemoteVolume {
  /// False where casting isn't available (Linux): no Cast button at all.
  bool get isSupported;

  /// Speakers found on the network while [startDiscovery] runs.
  List<CastTarget> get targets;

  /// The speaker playing, if casting.
  CastTarget? get castingTo;
  bool get isCasting => castingTo != null;

  /// Connecting to a speaker and loading the episode there.
  bool get isConnecting;

  bool get isPlaying;
  Duration get position;
  Duration? get duration;

  /// The episode on the speaker, while casting.
  NowPlaying? get item;

  /// The speaker's volume, from 0 to 1; null when unknown.
  @override
  double? get volume;
  @override
  Future<void> setVolume(double volume);

  /// Each episode that played to its end on the speaker.
  Stream<NowPlaying> get finished => _finished.stream;
  final _finished = StreamController<NowPlaying>.broadcast();

  /// For implementations: [item] ended on the speaker.
  @protected
  void reportFinished(NowPlaying item) => _finished.add(item);

  @override
  void dispose() {
    unawaited(_finished.close());
    super.dispose();
  }

  Future<void> startDiscovery();
  Future<void> stopDiscovery();

  /// Plays [item] on [target] from [from]; throws if the speaker can't be
  /// reached or doesn't take the episode.
  Future<void> cast(CastTarget target, NowPlaying item, Duration from);

  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration position);
  Future<void> seekBy(Duration offset) {
    var target = position + offset;
    if (target < Duration.zero) target = Duration.zero;
    final total = duration;
    if (total != null && target > total) target = total;
    return seekTo(target);
  }

  /// Ends casting; returns where the speaker was, to resume on the phone.
  Future<Duration> stopCasting();
}

/// Whether [item] can be cast: online episodes only.
bool canCast(NowPlaying item) => !item.episode.audioUrl.isScheme('file');

/// No casting (Linux): the Cast button is hidden.
class NoCaster extends Caster {
  @override
  bool get isSupported => false;
  @override
  List<CastTarget> get targets => const [];
  @override
  CastTarget? get castingTo => null;
  @override
  bool get isConnecting => false;
  @override
  bool get isPlaying => false;
  @override
  Duration get position => Duration.zero;
  @override
  Duration? get duration => null;
  @override
  NowPlaying? get item => null;
  @override
  double? get volume => null;
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> startDiscovery() async {}
  @override
  Future<void> stopDiscovery() async {}
  @override
  Future<void> cast(CastTarget target, NowPlaying item, Duration from) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> seekTo(Duration position) async {}
  @override
  Future<Duration> stopCasting() async => Duration.zero;
}
