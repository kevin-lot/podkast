import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:just_audio/just_audio.dart';

import '../library/settings.dart' show MemorySettings;
import '../models/episode.dart';
import '../models/podcast.dart';
import 'audio_player.dart';
import 'listening_history.dart';
import 'media_item.dart';
import 'playback.dart';
import 'playback_log.dart';
import 'podcast_sound.dart';
import 'queue_control.dart';
import 'queue_store.dart';
import 'remote_volume.dart';
import 'sleep_timer_control.dart';

/// How often the position is saved while playing.
const _saveInterval = Duration(seconds: 5);

/// How often the log notes where playback is.
const _tickInterval = Duration(minutes: 1);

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
  required PlaybackLog log,
  QueueStore? queueStore,
  AudioUriResolver? audioUriFor,
  String? unavailableReason,
}) async {
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.speech());
  // Another app's sound, a call, headphones unplugged: they pause playback.
  session.interruptionEventStream.listen(
    (event) => log.add(
      'interruption ${event.type.name} ${event.begin ? 'begins' : 'ends'}',
    ),
  );
  session.becomingNoisyEventStream.listen(
    (_) => log.add('becoming noisy (headphones unplugged)'),
  );

  final handler = await AudioService.init(
    builder: () {
      // Android's loudness enhancer, on the player's audio session.
      final boost = defaultTargetPlatform == TargetPlatform.android
          ? AndroidLoudnessBoost()
          : null;
      return PodkastAudioHandler(
        history: history,
        sounds: sounds,
        log: log,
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
      // The service stays in the foreground while paused: Android refuses
      // to start it again from the background (screen off), and without it
      // the app has no network. A pause from another app's sound (audio
      // focus), then the resume, would leave it so: the next streamed
      // episode can't load. After a long pause, stop() leaves the
      // foreground (see PodkastAudioHandler.stopAfterPause).
      androidStopForegroundOnPause: false,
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
    with SeekHandler, RemoteVolumeRouting, SleepTimerControl, QueueControl
    implements Playback {
  PodkastAudioHandler({
    required this.history,
    PodcastSoundStore? sounds,
    PlaybackLog? log,
    LoudnessBoost? boost,
    AudioPlayer? player,
    QueueStore? queueStore,
    AudioUriResolver? audioUriFor,
    this.unavailableReason,
    this.stopAfterPause = const Duration(minutes: 15),
  }) : sounds = sounds ?? PodcastSoundStore(MemorySettings()),
       _log = log ?? PlaybackLog.memory(),
       _boost = boost ?? const NoLoudnessBoost(),
       _player = player ?? createAudioPlayer(),
       queueStore = queueStore ?? InMemoryQueueStore(),
       _audioUriFor = audioUriFor ?? ((_, episode) => episode.audioUrl) {
    _subscriptions = [
      _player.playbackEventStream.listen(
        (_) => _broadcast(),
        onError: _onPlayerError,
      ),
      // Errors while playing (a connection lost mid-episode): since
      // just_audio 0.10 they come here, not as playbackEventStream errors.
      _player.errorStream.listen(_onPlaybackError),
      _player.playingStream.listen((playing) {
        _broadcast();
        _stopLater(playing: playing);
      }),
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
      onStateChange: (state) => _log.add('app ${state.name}'),
    );
  }

  @override
  final ListeningHistory history;

  @override
  final PodcastSoundStore sounds;

  final LoudnessBoost _boost;

  /// What the player does, to find why playback stops.
  final PlaybackLog _log;

  /// Paused this long, the player stops: the service leaves the foreground
  /// (and its wake lock), as the system expects of a player not playing.
  /// The episode stays in the mini player; Play loads it again.
  final Duration stopAfterPause;
  Timer? _pauseTimer;

  /// When [_log] last had a "tick" while playing.
  DateTime _lastTick = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  bool get canBoost => _boost is! NoLoudnessBoost;

  final AudioPlayer _player;
  @override
  final QueueStore queueStore;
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
  @override
  ValueListenable<NowPlaying?> get nowPlaying => _nowPlaying;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  ValueListenable<Duration> get position => _position;

  @override
  NowPlaying? get inPlayer => _nowPlaying.value;

  @override
  void broadcastState() => _broadcast();

  @override
  AudioPlayer get timedPlayer => _player;

  @override
  Duration? get knownDuration => _status.value.duration;

  /// Restores the queue, and the episode that was in the player, saved by a
  /// previous run. That episode shows in the mini player, paused at its saved
  /// position; it loads only when played.
  Future<void> loadQueue() async {
    final saved = await queueStore.load();
    final current = await queueStore.loadCurrent();
    if (current != null && _nowPlaying.value == null) {
      _nowPlaying.value = current;
      _showPaused(current);
    }
    restoreQueue(saved);
    _broadcast();
  }

  @override
  Future<void> playEpisode(Episode episode, Podcast podcast) async {
    final next = NowPlaying(episode: episode, podcast: podcast);
    final current = _nowPlaying.value;
    // Started by the user over another episode: that one goes first in the
    // queue, to resume after (and `next` leaves the queue).
    if (current != null && current != next && !_isFinished(current)) {
      await setQueue([current, ...upNext.value], playing: next);
    }
    await switchTo(episode, podcast);
  }

  /// Whether [item] needs no resuming: ended, listened to, or failed.
  bool _isFinished(NowPlaying item) =>
      (item == _nowPlaying.value &&
          (_status.value.phase == PlayerPhase.completed ||
              _status.value.error != null)) ||
      (history.progressOf(item.podcast, item.episode)?.isFinished ?? false);

  /// Loads and plays [episode], without touching the queue's order (used as
  /// is by the queue's own chaining, "next", and resuming at startup).
  @override
  Future<void> switchTo(Episode episode, Podcast podcast) async {
    final next = NowPlaying(episode: episode, podcast: podcast);
    if (_nowPlaying.value == next &&
        _status.value.error == null &&
        !_needsLoad) {
      return _player.playing ? null : play();
    }
    _needsLoad = false;

    await _saveProgress(); // The episode being replaced, if any.
    if (upNext.value.contains(next)) {
      await setQueue([...upNext.value]..remove(next));
    }

    final resumeAt = history.progressOf(podcast, episode)?.resumePosition;
    final item = mediaItemFor(next);
    _nowPlaying.value = next;
    unawaited(queueStore.saveCurrent(next));
    _completionRecorded = false;
    _position.value = resumeAt ?? Duration.zero;
    _status.value = PlaybackStatus(
      phase: PlayerPhase.loading,
      duration: episode.duration,
      speed: sounds.of(podcast.feedUrl).speed,
    );
    mediaItem.add(item);

    if (unavailableReason case final reason?) return _fail(reason);
    final uri = _audioUriFor(podcast, episode);
    _log.add(
      'load "${episode.title}" (${podcast.title}) at '
      '${logPosition(resumeAt ?? Duration.zero)} from '
      '${uri.isScheme('file') ? 'a file' : uri.host}',
    );
    try {
      await _player.setAudioSource(
        AudioSource.uri(uri, tag: item),
        initialPosition: resumeAt,
      );
      // Once loaded: on the episode before, still "completed", a speed
      // change would be seen as its end again, and chain the queue twice.
      await _applySound(podcast);
    } on PlayerInterruptedException {
      _log.add('load interrupted by another load');
      return; // Another episode was requested while this one was loading.
    } on PlayerException catch (e) {
      _log.add('load error ${e.code}: ${e.message}');
      return _onPlayerError(e);
    } on Exception catch (e) {
      // e.g. a PlatformException from a missing or broken audio backend.
      _log.add('load failed: $e');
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
    _log.add('play at ${logPosition(_player.position)}');
    final current = _nowPlaying.value;
    if (_needsLoad && current != null) {
      return switchTo(current.episode, current.podcast);
    }
    if (unavailableReason == null) unawaited(_player.play());
  }

  @override
  Future<void> pause() async {
    _log.add('pause at ${logPosition(_player.position)}');
    await _player.pause();
    await _saveProgress();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_needsLoad) return; // Nothing loaded yet: play first.
    _log.add(
      'seek ${logPosition(_player.position)} -> ${logPosition(position)}',
    );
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
    _log.add('stop at ${logPosition(_player.position)}');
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

  // ---- Queue (see QueueControl)

  @override
  Future<void> markPlayed(Episode episode, Podcast podcast) async {
    final item = NowPlaying(episode: episode, podcast: podcast);
    if (_nowPlaying.value != item) {
      return history.markPlayed(podcast, episode);
    }
    // Out of the player first: saving its position on the way out would
    // undo "played".
    await _leavePlayer();
    await history.markPlayed(podcast, episode);
  }

  /// The current episode leaves the player: the next queued one takes its
  /// place, playing if it was playing, else paused; or the player empties.
  Future<void> _leavePlayer() async {
    if (upNext.value.isEmpty) return _empty();
    if (_player.playing) return skipToNext();
    final next = upNext.value.first;
    await _saveProgress();
    await _player.stop();
    _nowPlaying.value = next;
    await setQueue(upNext.value.skip(1).toList(), playing: next);
    await queueStore.saveCurrent(next);
    _completionRecorded = false;
    _showPaused(next);
  }

  /// Nothing in the player any more: no mini player, no notification.
  Future<void> _empty() async {
    await _saveProgress();
    await _player.stop();
    _needsLoad = false;
    _nowPlaying.value = null;
    await queueStore.saveCurrent(null);
    _position.value = Duration.zero;
    _status.value = PlaybackStatus(speed: _player.speed);
    mediaItem.add(null);
    await super.stop();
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
    _log.add('completed');
    await _recordCompletion();
    if (stopsAtEndOfEpisode()) {
      await _player.pause();
      return;
    }
    await skipToNext();
  }

  /// Plans [stop] when playback pauses; playing again cancels it. Not while
  /// a Cast speaker plays: the phone's player waits, paused, to take over.
  void _stopLater({required bool playing}) {
    _pauseTimer?.cancel();
    if (playing || _nowPlaying.value == null || _needsLoad) return;
    _pauseTimer = Timer(stopAfterPause, () {
      if (_player.playing || playsRemotely) return;
      _log.add('paused for ${stopAfterPause.inMinutes} min: stop');
      unawaited(stop());
    });
  }

  Future<void> dispose() async {
    _pauseTimer?.cancel();
    await _saveProgress();
    disposeSleepTimer();
    disposeQueue();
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
    final tickAt = DateTime.now();
    if (_player.playing && tickAt.difference(_lastTick) >= _tickInterval) {
      _lastTick = tickAt;
      _log.add('tick ${_nativeState()}');
    }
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

  /// An error while playing (since just_audio 0.10, not a
  /// playbackEventStream error) stops the native player, while it still
  /// says "playing": it shows, and Play loads the episode again. No retry
  /// of its own: the log keeps the error, to find its cause.
  void _onPlaybackError(PlayerException error) {
    if (_nowPlaying.value == null) return;
    _log.add(
      'playback error ${error.code}: ${error.message}; ${_nativeState()}',
    );
    _fail('Playback stopped: ${error.message ?? 'error ${error.code}'}');
  }

  void _onPlayerError(Object error, [StackTrace? _]) => _fail(
    error is PlayerException
        ? error.message ?? 'Playback failed'
        : 'Playback failed',
  );

  void _fail(String message) {
    _log.add('failed: $message');
    // Play tries to load it again.
    _needsLoad = _nowPlaying.value != null;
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

  /// The native player's state, as the log shows it: its last reported
  /// position, how long ago, and the buffered part.
  String _nativeState() {
    final event = _player.playbackEvent;
    final age = DateTime.now().difference(event.updateTime);
    return '${_player.processingState.name} '
        'playing=${_player.playing} '
        'at ${logPosition(_player.position)} '
        '(reported ${logPosition(event.updatePosition)}, '
        '${age.inSeconds} s ago) '
        'buffered ${logPosition(_player.bufferedPosition)}';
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
    if (phase != _status.value.phase ||
        _player.playing != _status.value.playing) {
      _log.add('state ${_nativeState()}');
    }

    _status.value = _status.value.copyWith(
      playing: _player.playing,
      phase: phase,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      clearError: phase != PlayerPhase.idle,
    );
    if (phase == PlayerPhase.completed) unawaited(_onCompleted());
    // Seeking back after the end makes it a normal listen again.
    if (phase == PlayerPhase.ready) _completionRecorded = false;

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.rewind,
          _player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.fastForward,
          if (upNext.value.isNotEmpty) MediaControl.skipToNext,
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
