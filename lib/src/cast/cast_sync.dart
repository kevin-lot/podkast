/// Keeps the app in step with the episode on a Cast speaker: see
/// [CastSync].
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../playback/playback.dart';
import 'caster.dart';

/// While casting, the speaker plays, not the phone. This keeps the rest of
/// the app as if it were playing here:
/// - listening progress is saved as the speaker moves (every
///   [saveEvery] of listening, and on pause), so the episode resumes there
///   on the phone, or later;
/// - the phone's volume keys and the system volume panel set the speaker's
///   volume;
/// - an episode that ends on the speaker is marked as played, and the next
///   queued one plays on the same speaker, as on the phone; with nothing
///   queued (or a file on the phone next, which can't be cast), casting
///   ends.
class CastSync {
  CastSync({
    required this._caster,
    required this._playback,
    this.saveEvery = const Duration(seconds: 5),
  });

  final Caster _caster;
  final Playback _playback;
  final Duration saveEvery;

  StreamSubscription<NowPlaying>? _finished;
  Duration? _saved;
  bool _wasPlaying = false;

  void start() {
    _caster.addListener(_onChange);
    _finished = _caster.finished.listen(_onFinished);
  }

  void dispose() {
    _caster.removeListener(_onChange);
    unawaited(_finished?.cancel());
  }

  void _onChange() {
    _playback.routeVolumeTo(_caster.isCasting ? _caster : null);
    final item = _caster.item;
    final playing = _caster.isPlaying;
    if (item == null) {
      _saved = null;
      _wasPlaying = false;
      return;
    }
    final position = _caster.position;
    final paused = _wasPlaying && !playing;
    _wasPlaying = playing;
    final saved = _saved;
    if (!paused && saved != null && (position - saved).abs() < saveEvery) {
      return;
    }
    _saved = position;
    unawaited(
      _playback.history.record(
        item.podcast,
        item.episode,
        position: position,
        duration: _caster.duration,
      ),
    );
  }

  Future<void> _onFinished(NowPlaying ended) async {
    final target = _caster.castingTo;
    // Out of the phone's player too: the next one takes its place there.
    await _playback.markPlayed(ended.episode, ended.podcast);
    final next = _playback.nowPlaying.value;
    if (target == null || next == null || !canCast(next)) {
      await _caster.stopCasting();
      return;
    }
    final from =
        _playback.history
            .progressOf(next.podcast, next.episode)
            ?.resumePosition ??
        Duration.zero;
    try {
      await _caster.cast(target, next, from);
    } on Exception catch (e) {
      debugPrint('Cast of the next episode failed: $e');
      await _caster.stopCasting();
    }
  }
}
