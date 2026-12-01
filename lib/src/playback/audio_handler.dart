import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:just_audio/just_audio.dart';

import '../models/episode.dart';
import '../models/podcast.dart';
import 'audio_player.dart';
import 'listening_history.dart';
import 'media_item.dart';
import 'playback.dart';
import 'podcast_sound.dart';
import '../library/settings.dart' show MemorySettings;
import 'queue_store.dart';
import 'remote_volume.dart';
import 'sleep_timer_control.dart';

/// How often the position is saved while playing.
const _saveInterval = Duration(seconds: 5);

/// Starts the background audio service and returns the app's [Playback].
///
/// On Android this wires the media notification, lock-screen and headset
/// controls. On Linux `audio_service` is a no-op and playback stays in-app.
///
/// Pass [unavailableReason] when the audio backend failed to load: the app
/// still runs, and trying to play shows that reason instead of crashing.
Future<PodkastAudioHandler> initPlayback({
  required ListeningHistory history,
  required PodcastSoundStore sounds,
  QueueStore? queueStore,
  AudioUriResolver? audioUriFor,
  String? unavailableReason,
}) async {
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.speech());

  final handler = await AudioService.init(
    builder: () {
      // Android's loudness enhancer, on the player's audio session.
      final boost = defaultTargetPlatform == TargetPlatform.android
          ? AndroidLoudnessBoost()
          : null;
      return PodkastAudioHandler(
        history: history,
        sounds: sounds,
        boost: boost,
        player: boost == null
            ? null
            : createAudioPlayer(pipeline: boost.pipeline),
        queueStore: queueStore,
        audioUriFor: audioUriFor,
        unavailableReason: unavailableReason,
      );
    },
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'me.kevinlot.podkast.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      rewindInterval: rewindInterval,
      fastForwardInterval: fastForwardInterval,
    ),
  );
  await handler.loadQueue();
  return handler;
}

/// Where to play an episode from: a downloaded file, or its URL.
typedef AudioUriResolver = Uri Function(Podcast podcast, Episode episode);

/// Bridges just_audio to `audio_service` (system media controls) and
/// exposes the state the UI listens to through [Playback].
class PodkastAudioHandler extends BaseAudioHandler
    with SeekHandler, RemoteVolumeRouting, SleepTimerControl
    implements Playback {
  PodkastAudioHandler({
    required this.history,
    PodcastSoundStore? sounds,
    LoudnessBoost? boost,
    AudioPlayer? player,
    QueueStore? queueStore,
    AudioUriResolver? audioUriFor,
    this.unavailableReason,
  }) : sounds = sounds ?? PodcastSoundStore(MemorySettings()),
       _boost = boost ?? const NoLoudnessBoost(),
       _player = player ?? createAudioPlayer(),
       _queueStore = queueStore ?? InMemoryQueueStore(),
       _audioUriFor = audioUriFor ?? ((_, episode) => episode.audioUrl) {
    _subscriptions = [
      _player.playbackEventStream.listen(
        (_) => _broadcast(),
        onError: _onPlayerError,
      ),
      _player.playingStream.listen((_) => _broadcast()),
      // Each podcast's speed, set as its episode loads: shown at once.
      _player.speedStream.listen((_) => _broadcast()),
      _player.durationStream.listen(_onDuration),
      _player.positionStream.listen(_onPosition),
    ];
    // Save before the OS may suspend or kill the app.
    _lifecycle = AppLifecycleListener(
      onInactive: _saveProgress,
      onHide: _saveProgress,
      onDetach: _saveProgress,
    );
  }

  @override
  final ListeningHistory history;

  @override
  final PodcastSoundStore sounds;

  final LoudnessBoost _boost;

  @override
  bool get canBoost => _boost is! NoLoudnessBoost;

  final AudioPlayer _player;
  final QueueStore _queueStore;
  final AudioUriResolver _audioUriFor;

  /// Why audio can't play on this device, if it can't.
  final String? unavailableReason;
  late final List<StreamSubscription<Object?>> _subscriptions;
  late final AppLifecycleListener _lifecycle;
  DateTime _lastSavedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _completionRecorded = false;

  /// The episode in [nowPlaying] was restored and not loaded in the player.
  bool _needsLoad = false;

  final _nowPlaying = ValueNotifier<NowPlaying?>(null);
  final _status = ValueNotifier(const PlaybackStatus());
  final _position = ValueNotifier(Duration.zero);
  final _queue = ValueNotifier<List<NowPlaying>>(const []);
  @override
  ValueListenable<NowPlaying?> get nowPlaying => _nowPlaying;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  ValueListenable<Duration> get position => _position;

  @override
  ValueListenable<List<NowPlaying>> get upNext => _queue;

  @override
  AudioPlayer get timedPlayer => _player;

  @override
  Duration? get knownDuration => _status.value.duration;

  /// Restores the queue, and the episode that was in the player, saved by a
  /// previous run. That episode shows in the mini player, paused at its saved
  /// position; it loads only when played.
  Future<void> loadQueue() async {
    final saved = await _queueStore.load();
    final current = await _queueStore.loadCurrent();
    if (current != null && _nowPlaying.value == null) {
      _nowPlaying.value = current;
      _showPaused(current);
    }
    _queue.value = List.unmodifiable(
      _unique(saved, playing: _nowPlaying.value),
    );
    _broadcast();
  }

  @override
  Future<void> playEpisode(Episode episode, Podcast podcast) async {
    final next = NowPlaying(episode: episode, podcast: podcast);
    final current = _nowPlaying.value;
    // Started by the user over another episode: that one goes first in the
    // queue, to resume after (and `next` leaves the queue).
    if (current != null && current != next && !_isFinished(current)) {
      await _setQueue([current, ..._queue.value], playing: next);
    }
    await _switchTo(episode, podcast);
  }

  /// Whether [item] needs no resuming: ended, listened to, or failed.
  bool _isFinished(NowPlaying item) =>
      (item == _nowPlaying.value &&
          (_status.value.phase == PlayerPhase.completed ||
              _status.value.error != null)) ||
      (history.progressOf(item.podcast, item.episode)?.isFinished ?? false);

  /// Loads and plays [episode], without touching the queue's order (used as
  /// is by the queue's own chaining, "next", and resuming at startup).
  Future<void> _switchTo(Episode episode, Podcast podcast) async {
    final next = NowPlaying(episode: episode, podcast: podcast);
    if (_nowPlaying.value == next &&
        _status.value.error == null &&
        !_needsLoad) {
      return _player.playing ? null : play();
    }
    _needsLoad = false;

    await _saveProgress(); // The episode being replaced, if any.
    if (_queue.value.contains(next)) {
      await _setQueue([..._queue.value]..remove(next));
    }

    final resumeAt = history.progressOf(podcast, episode)?.resumePosition;
    final item = mediaItemFor(next);
    _nowPlaying.value = next;
    unawaited(_queueStore.saveCurrent(next));
    _completionRecorded = false;
    _position.value = resumeAt ?? Duration.zero;
    _status.value = PlaybackStatus(
      phase: PlayerPhase.loading,
      duration: episode.duration,
      speed: sounds.of(podcast.feedUrl).speed,
    );
    mediaItem.add(item);

    if (unavailableReason case final reason?) return _fail(reason);
    try {
      await _player.setAudioSource(
        AudioSource.uri(_audioUriFor(podcast, episode), tag: item),
        initialPosition: resumeAt,
      );
      // Once loaded: on the episode before, still "completed", a speed
      // change would be seen as its end again, and chain the queue twice.
      await _applySound(podcast);
    } on PlayerInterruptedException {
      return; // Another episode was requested while this one was loading.
    } on PlayerException catch (e) {
      return _onPlayerError(e);
    } on Exception catch (e) {
      // e.g. a PlatformException from a missing or broken audio backend.
      debugPrint('Playback failed: $e');
      return _fail('Playback failed');
    }
    await play();
    // Progress shows from the start (lists fill their ring from it), then
    // every 5 s while playing.
    _lastSavedAt = DateTime.now();
    await history.record(
      podcast,
      episode,
      position: resumeAt ?? Duration.zero,
      duration: _player.duration ?? episode.duration,
    );
  }

  // `AudioPlayer.play` completes only when playback pauses, so don't wait.
  @override
  Future<void> play() async {
    final current = _nowPlaying.value;
    if (_needsLoad && current != null) {
      return _switchTo(current.episode, current.podcast);
    }
    if (unavailableReason == null) unawaited(_player.play());
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    await _saveProgress();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_needsLoad) return; // Nothing loaded yet: play first.
    await _player.seek(position);
    await _saveProgress();
  }

  @override
  Future<void> seekBy(Duration offset) {
    final duration = _player.duration ?? _status.value.duration;
    var target = _player.position + offset;
    if (target < Duration.zero) target = Duration.zero;
    if (duration != null && target > duration) target = duration;
    return seek(target);
  }

  @override
  Future<void> rewind() => seekBy(-rewindInterval);

  @override
  Future<void> fastForward() => seekBy(fastForwardInterval);

  @override
  Future<void> setSpeed(double speed) async {
    if (_nowPlaying.value case final current?) {
      await sounds.setSpeed(current.podcast.feedUrl, speed);
    }
    await _player.setSpeed(speed);
  }

  @override
  Future<void> setBoost(int db) async {
    if (_nowPlaying.value case final current?) {
      await sounds.setBoost(current.podcast.feedUrl, db);
    }
    await _boost.setGain(db);
  }

  /// [podcast]'s speed and boost, on the player.
  Future<void> _applySound(Podcast podcast) async {
    final sound = sounds.of(podcast.feedUrl);
    await _player.setSpeed(sound.speed);
    await _boost.setGain(sound.boostDb);
  }

  /// The system's "stop" (e.g. the media notification swiped away while
  /// paused): releases the player and ends the service, but the episode
  /// stays in the mini player, paused at its saved position, as after a
  /// restart. Playing loads it again.
  @override
  Future<void> stop() async {
    await _saveProgress();
    await _player.stop();
    if (_nowPlaying.value case final current?) _showPaused(current);
    await super.stop();
  }

  /// [current] shown, paused at its saved position, not loaded yet.
  void _showPaused(NowPlaying current) {
    final NowPlaying(:podcast, :episode) = current;
    final progress = history.progressOf(podcast, episode);
    _needsLoad = true;
    _position.value = progress?.resumePosition ?? Duration.zero;
    _status.value = PlaybackStatus(
      duration: progress?.duration ?? episode.duration,
      speed: sounds.of(podcast.feedUrl).speed,
    );
    mediaItem.add(mediaItemFor(current));
    // Its own speed and boost, shown before it's loaded.
    unawaited(_applySound(podcast));
  }

  // ---- Queue

  @override
  Future<void> addToQueue(Episode episode, Podcast podcast) async {
    final item = NowPlaying(episode: episode, podcast: podcast);
    // Nothing in the player: no point queueing, play it.
    if (_nowPlaying.value == null) return playEpisode(episode, podcast);
    if (item == _nowPlaying.value) return;
    await _setQueue([..._queue.value.where((i) => i != item), item]);
  }

  @override
  Future<void> playNext(Episode episode, Podcast podcast) async {
    final item = NowPlaying(episode: episode, podcast: podcast);
    if (_nowPlaying.value == null) return playEpisode(episode, podcast);
    if (item == _nowPlaying.value) return;
    await _setQueue([item, ..._queue.value.where((i) => i != item)]);
  }

  @override
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.value.length) return;
    await _setQueue([..._queue.value]..removeAt(index));
  }

  @override
  Future<void> moveInQueue(int from, int to) async {
    final items = [..._queue.value];
    if (from < 0 || from >= items.length) return;
    final item = items.removeAt(from);
    items.insert(to.clamp(0, items.length), item);
    await _setQueue(items);
  }

  @override
  Future<void> clearQueue() => _setQueue(const []);

  @override
  Future<void> skipToNext() async {
    if (_queue.value.isEmpty) return;
    final next = _queue.value.first;
    // Moving on: the current episode doesn't go back in the queue.
    await _switchTo(next.episode, next.podcast);
  }

  @override
  Future<void> markPlayed(Episode episode, Podcast podcast) async {
    final item = NowPlaying(episode: episode, podcast: podcast);
    if (_nowPlaying.value != item) {
      return history.markPlayed(podcast, episode);
    }
    // Out of the player first: saving its position on the way out would
    // undo "played".
    if (_queue.value.isEmpty) {
      await _empty();
    } else if (_player.playing) {
      await skipToNext();
    } else {
      final next = _queue.value.first;
      await _saveProgress();
      await _player.stop();
      _nowPlaying.value = next;
      await _setQueue(_queue.value.skip(1).toList(), playing: next);
      await _queueStore.saveCurrent(next);
      _completionRecorded = false;
      _showPaused(next);
    }
    await history.markPlayed(podcast, episode);
  }

  /// Nothing in the player any more: no mini player, no notification.
  Future<void> _empty() async {
    await _saveProgress();
    await _player.stop();
    _needsLoad = false;
    _nowPlaying.value = null;
    await _queueStore.saveCurrent(null);
    _position.value = Duration.zero;
    _status.value = PlaybackStatus(speed: _player.speed);
    mediaItem.add(null);
    await super.stop();
  }

  @override
  Future<void> playFromQueue(int index) async {
    if (index < 0 || index >= _queue.value.length) return;
    final picked = _queue.value[index];
    // Same as starting it from a list: out of the queue, current goes first.
    await playEpisode(picked.episode, picked.podcast);
  }

  /// [playing] is the episode that will be in the player (by default the
  /// current one): it never stays in the queue.
  Future<void> _setQueue(List<NowPlaying> items, {NowPlaying? playing}) async {
    final queue = _unique(items, playing: playing ?? _nowPlaying.value);
    _queue.value = List.unmodifiable(queue);
    _broadcast(); // The "next" system control depends on it.
    await _queueStore.save(queue);
  }

  /// Each episode at most once, and never the one in the player.
  List<NowPlaying> _unique(Iterable<NowPlaying> items, {NowPlaying? playing}) {
    final seen = <NowPlaying>{?playing};
    return [
      for (final item in items)
        if (seen.add(item)) item,
    ];
  }

  /// At the end of an episode: mark it played, then either stop (sleep timer
  /// set to the end of the episode) or chain the next queued episode.
  ///
  /// The player is still "playing" when an episode completes, and loading
  /// the next one keeps it so: on Android the service stays in the
  /// foreground with its wake lock, so the queue carries on with the screen
  /// off or locked.
  Future<void> _onCompleted() async {
    if (_completionRecorded) return;
    await _recordCompletion();
    if (stopsAtEndOfEpisode()) {
      await _player.pause();
      return;
    }
    await skipToNext();
  }

  Future<void> dispose() async {
    await _saveProgress();
    disposeSleepTimer();
    _queue.dispose();
    _lifecycle.dispose();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
    _nowPlaying.dispose();
    _status.dispose();
    _position.dispose();
  }

  void _onPosition(Duration position) {
    _position.value = position;
    final now = DateTime.now();
    if (_player.playing && now.difference(_lastSavedAt) >= _saveInterval) {
      unawaited(_saveProgress());
    }
  }

  /// Persists the current episode's position, unless there's nothing
  /// meaningful to save (no episode, failed, still loading, or finished).
  Future<void> _saveProgress() async {
    final current = _nowPlaying.value;
    final status = _status.value;
    if (current == null ||
        status.error != null ||
        status.phase != PlayerPhase.ready) {
      return;
    }
    _lastSavedAt = DateTime.now();
    await history.record(
      current.podcast,
      current.episode,
      position: _player.position,
      duration: _player.duration ?? status.duration,
    );
  }

  Future<void> _recordCompletion() async {
    final current = _nowPlaying.value;
    if (current == null || _completionRecorded) return;
    _completionRecorded = true;
    final duration = _player.duration ?? _status.value.duration;
    await history.record(
      current.podcast,
      current.episode,
      position: duration ?? _player.position,
      duration: duration,
      completed: true,
    );
  }

  void _onDuration(Duration? duration) {
    if (duration == null) return;
    _status.value = _status.value.copyWith(duration: duration);
    final item = mediaItem.value;
    if (item != null && item.duration != duration) {
      mediaItem.add(item.copyWith(duration: duration));
    }
  }

  void _onPlayerError(Object error, [StackTrace? _]) => _fail(
    error is PlayerException
        ? error.message ?? 'Playback failed'
        : 'Playback failed',
  );

  void _fail(String message) {
    _status.value = _status.value.copyWith(
      playing: false,
      phase: PlayerPhase.idle,
      error: message,
    );
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.error,
        playing: false,
        errorMessage: message,
      ),
    );
  }

  void _broadcast() {
    final phase = switch (_player.processingState) {
      ProcessingState.idle => PlayerPhase.idle,
      ProcessingState.loading ||
      ProcessingState.buffering => PlayerPhase.loading,
      ProcessingState.ready => PlayerPhase.ready,
      ProcessingState.completed => PlayerPhase.completed,
    };
    // Keep an error visible until a new episode loads.
    if (_status.value.error != null && phase == PlayerPhase.idle) return;

    _status.value = _status.value.copyWith(
      playing: _player.playing,
      phase: phase,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      clearError: phase != PlayerPhase.idle,
    );
    if (phase == PlayerPhase.completed) {
      unawaited(_onCompleted());
    } else if (phase == PlayerPhase.ready) {
      // Seeking back after the end makes it a normal listen again.
      _completionRecorded = false;
    }

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.rewind,
          _player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.fastForward,
          if (_queue.value.isNotEmpty) MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (phase) {
          PlayerPhase.idle => AudioProcessingState.idle,
          PlayerPhase.loading => AudioProcessingState.buffering,
          PlayerPhase.ready => AudioProcessingState.ready,
          PlayerPhase.completed => AudioProcessingState.completed,
        },
        playing: _player.playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }
}
