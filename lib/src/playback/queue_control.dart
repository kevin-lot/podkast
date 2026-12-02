/// The "up next" queue, run by the player: see [QueueControl].
library;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../models/episode.dart';
import '../models/podcast.dart';
import 'playback.dart';
import 'queue_store.dart';

/// The episodes to play after the current one, in order, kept in
/// [queueStore] across restarts. An episode is in it at most once, and
/// never while it's in the player.
mixin QueueControl on BaseAudioHandler {
  final _upNext = ValueNotifier<List<NowPlaying>>(const []);

  /// Where the queue is kept across restarts.
  @protected
  QueueStore get queueStore;

  /// The episode in the player, if any.
  @protected
  NowPlaying? get inPlayer;

  /// Plays [episode] now: see `Playback.playEpisode`.
  Future<void> playEpisode(Episode episode, Podcast podcast);

  /// Loads and plays [episode] without reordering the queue.
  @protected
  Future<void> switchTo(Episode episode, Podcast podcast);

  /// Tells the system what changed: its "next" control depends on the
  /// queue.
  @protected
  void broadcastState();

  /// See `Playback.upNext`.
  ValueListenable<List<NowPlaying>> get upNext => _upNext;

  /// See `Playback.addToQueue`.
  Future<void> addToQueue(Episode episode, Podcast podcast) async {
    final item = NowPlaying(episode: episode, podcast: podcast);
    // Nothing in the player: no point queueing, play it.
    if (inPlayer == null) return playEpisode(episode, podcast);
    if (item == inPlayer) return;
    await setQueue([..._upNext.value.where((i) => i != item), item]);
  }

  /// See `Playback.playNext`.
  Future<void> playNext(Episode episode, Podcast podcast) async {
    final item = NowPlaying(episode: episode, podcast: podcast);
    if (inPlayer == null) return playEpisode(episode, podcast);
    if (item == inPlayer) return;
    await setQueue([item, ..._upNext.value.where((i) => i != item)]);
  }

  /// See `Playback.removeFromQueue`.
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _upNext.value.length) return;
    await setQueue([..._upNext.value]..removeAt(index));
  }

  /// See `Playback.moveInQueue`.
  Future<void> moveInQueue(int from, int to) async {
    final items = [..._upNext.value];
    if (from < 0 || from >= items.length) return;
    final item = items.removeAt(from);
    items.insert(to.clamp(0, items.length), item);
    await setQueue(items);
  }

  /// See `Playback.clearQueue`.
  Future<void> clearQueue() => setQueue(const []);

  @override
  Future<void> skipToNext() async {
    if (_upNext.value.isEmpty) return;
    final next = _upNext.value.first;
    // Moving on: the current episode doesn't go back in the queue.
    await switchTo(next.episode, next.podcast);
  }

  /// See `Playback.playFromQueue`.
  Future<void> playFromQueue(int index) async {
    if (index < 0 || index >= _upNext.value.length) return;
    final picked = _upNext.value[index];
    // Same as starting it from a list: out of the queue, current goes first.
    await playEpisode(picked.episode, picked.podcast);
  }

  /// Sets and saves the queue. [playing] is the episode that will be in the
  /// player (by default the current one): it never stays in the queue.
  @protected
  Future<void> setQueue(List<NowPlaying> items, {NowPlaying? playing}) async {
    final queue = _unique(items, playing: playing ?? inPlayer);
    _upNext.value = List.unmodifiable(queue);
    broadcastState();
    await queueStore.save(queue);
  }

  /// The queue saved by a previous run, shown again (not saved again).
  @protected
  void restoreQueue(Iterable<NowPlaying> saved) {
    _upNext.value = List.unmodifiable(_unique(saved, playing: inPlayer));
  }

  @protected
  void disposeQueue() => _upNext.dispose();

  /// Each episode at most once, and never the one in the player.
  static List<NowPlaying> _unique(
    Iterable<NowPlaying> items, {
    NowPlaying? playing,
  }) {
    final seen = <NowPlaying>{?playing};
    return [
      for (final item in items)
        if (seen.add(item)) item,
    ];
  }
}
