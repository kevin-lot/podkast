/// The state of the player and of the stores, as providers.
///
/// The stores stay plain Dart (`ChangeNotifier`, `ValueListenable`): they
/// are used outside the UI too (the audio service, the feed refresher).
/// These providers follow them and expose values; Riverpod compares values
/// with `==`, so a widget rebuilds only when what it reads changes (one
/// episode's progress, not the whole history).
library;

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../cast/caster.dart';
import '../data/podcast_index_client.dart';
import '../data/rss_feed.dart';
import '../library/downloads.dart';
import '../local/local_library.dart';
import '../models/episode.dart';
import '../models/podcast.dart';
import '../playback/listening_history.dart';
import '../playback/playback.dart';
import '../playback/podcast_sound.dart';
import '../playback/sleep_timer.dart';
import 'services.dart';

part 'state.g.dart';

/// Recomputes the provider whenever [source] notifies, and stops following
/// it when the provider is disposed.
void _follow(Ref ref, Listenable source) {
  void changed() => ref.invalidateSelf();
  source.addListener(changed);
  ref.onDispose(() => source.removeListener(changed));
}

T _value<T>(Ref ref, ValueListenable<T> source) {
  _follow(ref, source);
  return source.value;
}

// Player.

/// The episode in the player, or null.
@riverpod
NowPlaying? nowPlaying(Ref ref) =>
    _value(ref, ref.watch(playbackProvider).nowPlaying);

@riverpod
PlaybackStatus playbackStatus(Ref ref) =>
    _value(ref, ref.watch(playbackProvider).status);

/// Where playback is, updated several times a second.
@riverpod
Duration playbackPosition(Ref ref) =>
    _value(ref, ref.watch(playbackProvider).position);

/// The queue, in order.
@riverpod
List<NowPlaying> upNext(Ref ref) =>
    _value(ref, ref.watch(playbackProvider).upNext);

/// The speed and boost of the podcast in the player, or null.
@riverpod
PodcastSound? currentSound(Ref ref) {
  final playback = ref.watch(playbackProvider);
  _follow(ref, playback.sounds);
  return switch (ref.watch(nowPlayingProvider)) {
    final current? => playback.sounds.of(current.podcast.feedUrl),
    null => null,
  };
}

@riverpod
SleepTimerState? sleepTimer(Ref ref) =>
    _value(ref, ref.watch(playbackProvider).sleepTimer);

// Stores.

/// Saved progress of one episode.
@riverpod
EpisodeProgress? episodeProgress(Ref ref, Podcast podcast, Episode episode) {
  final history = ref.watch(historyProvider);
  _follow(ref, history);
  return history.progressOf(podcast, episode);
}

/// The guids of [podcast]'s episodes listened to the end, live.
///
/// Recomputed on every change to the history (every 5 s while playing),
/// but only a different set notifies: a new set with the same guids would
/// rebuild the whole podcast page each time.
@riverpod
class PlayedEpisodes extends _$PlayedEpisodes {
  @override
  Set<String> build(Podcast podcast) {
    final history = ref.watch(historyProvider);
    _follow(ref, history);
    return history.finishedGuidsOf(podcast);
  }

  @override
  bool updateShouldNotify(Set<String> previous, Set<String> next) =>
      !setEquals(previous, next);
}

/// Episode lists hide the played episodes: one choice for every podcast,
/// kept across runs.
@Riverpod(keepAlive: true)
class HidePlayed extends _$HidePlayed {
  static const _key = 'episodes.hidePlayed';

  @override
  bool build() {
    _load();
    return false;
  }

  Future<void> _load() async {
    final saved = await ref.read(settingsProvider).getBool(_key);
    if (saved != null && ref.mounted) state = saved;
  }

  Future<void> toggle() async {
    state = !state;
    await ref.read(settingsProvider).setBool(_key, state);
  }
}

/// One episode's download, or null.
@riverpod
DownloadInfo? downloadInfo(Ref ref, Podcast podcast, Episode episode) {
  final downloads = ref.watch(downloadsProvider);
  _follow(ref, downloads);
  return downloads.infoFor(podcast, episode);
}

/// The save to the device of [podcast] in progress, or null. A snapshot:
/// the job itself changes in place.
@riverpod
({int total, int handled, DateTime? waitingUntil})? archiveProgress(
  Ref ref,
  Podcast podcast,
) {
  final archive = ref.watch(archiveProvider);
  _follow(ref, archive);
  return switch (archive.jobFor(podcast)) {
    final job? => (
      total: job.total,
      handled: job.handled,
      waitingUntil: job.waitingUntil,
    ),
    null => null,
  };
}

/// Every download, most recent first, and the space used.
@riverpod
({List<DownloadInfo> all, int bytesOnDisk}) downloadList(Ref ref) {
  final downloads = ref.watch(downloadsProvider);
  _follow(ref, downloads);
  return (all: downloads.all, bytesOnDisk: downloads.totalBytesOnDisk);
}

/// The subscriptions, sorted by title.
@riverpod
List<Podcast> subscribedPodcasts(Ref ref) {
  final subscriptions = ref.watch(subscriptionsProvider);
  _follow(ref, subscriptions);
  return subscriptions.podcasts;
}

@riverpod
bool isSubscribed(Ref ref, Uri feedUrl) => ref
    .watch(subscribedPodcastsProvider)
    .any((podcast) => podcast.feedUrl == feedUrl);

/// What the podcast list and the settings show of the folder.
typedef LocalFolderState = ({
  String? folder,
  LocalAccess access,
  List<PodcastFeed>? shows,
  bool isScanning,
  bool folderMissing,
});

@riverpod
LocalFolderState localFolder(Ref ref) {
  final library = ref.watch(localLibraryProvider);
  _follow(ref, library);
  return (
    folder: library.folder,
    access: library.access,
    shows: library.shows,
    isScanning: library.isScanning,
    folderMissing: library.folderMissing,
  );
}

/// The user's Podcast Index key; null when not set.
@riverpod
PodcastIndexCredentials? podcastIndexCredentials(Ref ref) {
  final store = ref.watch(podcastIndexKeyProvider);
  _follow(ref, store);
  return store.credentials;
}

/// What the players show of Google Cast.
typedef CastState = ({
  bool isSupported,
  List<CastTarget> targets,
  CastTarget? castingTo,
  bool isConnecting,
  bool isPlaying,
  Duration position,
  Duration? duration,
});

extension CastControl on CastState {
  /// Play and pause go to the Cast speaker: casting, or connecting to it.
  bool get onSpeaker => castingTo != null || isConnecting;
}

@riverpod
CastState castState(Ref ref) {
  final caster = ref.watch(casterProvider);
  _follow(ref, caster);
  return (
    isSupported: caster.isSupported,
    targets: caster.targets,
    castingTo: caster.castingTo,
    isConnecting: caster.isConnecting,
    isPlaying: caster.isPlaying,
    position: caster.position,
    duration: caster.duration,
  );
}
