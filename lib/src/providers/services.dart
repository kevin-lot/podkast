/// The app's services, as Riverpod providers.
///
/// Each is created by `main` (some need async setup: the database, the
/// audio service) and handed to the [ProviderScope] as an override; tests
/// override them with fakes. Reading one that wasn't overridden is a setup
/// error.
library;

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../cast/caster.dart';
import '../data/episode_source.dart';
import '../data/podcast_index_client.dart';
import '../library/cover_seeds.dart';
import '../library/downloads.dart';
import '../library/feed_repository.dart';
import '../library/podcast_archive.dart';
import '../library/podcast_index_key.dart';
import '../library/settings.dart';
import '../library/storage_space.dart';
import '../library/subscriptions.dart';
import '../library/trending_store.dart';
import '../local/local_library.dart';
import '../playback/listening_history.dart';
import '../playback/playback.dart';
import '../ratings/apple_ratings.dart';

part 'services.g.dart';

Never _notOverridden(String name) =>
    throw UnimplementedError('$name: override it in the ProviderScope');

@Riverpod(keepAlive: true)
Playback playback(Ref ref) => _notOverridden('playback');

/// The stored colours of the covers. `main` gives the ones in the
/// database; without it (tests), they are kept in memory only.
@Riverpod(keepAlive: true)
CoverSeeds coverSeeds(Ref ref) => CoverSeeds();

/// Saved listening progress (the player's).
@Riverpod(keepAlive: true)
ListeningHistory history(Ref ref) => ref.watch(playbackProvider).history;

@Riverpod(keepAlive: true)
SubscriptionStore subscriptions(Ref ref) => _notOverridden('subscriptions');

@Riverpod(keepAlive: true)
DownloadManager downloads(Ref ref) => _notOverridden('downloads');

/// Saves whole podcasts into the device folder.
@Riverpod(keepAlive: true)
PodcastArchive archive(Ref ref) => _notOverridden('archive');

/// Online feeds, stored in the database.
@Riverpod(keepAlive: true)
FeedRepository feeds(Ref ref) => _notOverridden('feeds');

/// The podcasts folder on the device.
@Riverpod(keepAlive: true)
LocalLibrary localLibrary(Ref ref) => _notOverridden('localLibrary');

/// The user's Podcast Index key and secret (see the settings).
@Riverpod(keepAlive: true)
PodcastIndexKeyStore podcastIndexKey(Ref ref) =>
    _notOverridden('podcastIndexKey');

/// Podcast Index search and trending.
@Riverpod(keepAlive: true)
PodcastDirectory directory(Ref ref) => _notOverridden('directory');

/// Google Cast (a [NoCaster] where unavailable).
@Riverpod(keepAlive: true)
Caster caster(Ref ref) => _notOverridden('caster');

@Riverpod(keepAlive: true)
AppleRatings ratings(Ref ref) => _notOverridden('ratings');

@Riverpod(keepAlive: true)
TrendingStore trending(Ref ref) => _notOverridden('trending');

/// Small user choices, kept across runs.
@Riverpod(keepAlive: true)
Settings settings(Ref ref) => SharedPreferencesSettings();

/// Free space, checked before downloading.
@Riverpod(keepAlive: true)
StorageSpace storageSpace(Ref ref) => const DeviceStorageSpace();

/// Picks a folder; `null` when cancelled. The system picker, but tests.
typedef FolderPicker = Future<String?> Function({String? initialDirectory});

@Riverpod(keepAlive: true)
FolderPicker folderPicker(Ref ref) =>
    ({String? initialDirectory}) =>
        getDirectoryPath(initialDirectory: initialDirectory);

/// Where a podcast's episodes come from: its folder on the device, or its
/// feed stored in the database.
@Riverpod(keepAlive: true)
EpisodeSource episodeSource(Ref ref, Uri feedUrl) => feedUrl.isScheme('file')
    ? ref.watch(localLibraryProvider)
    : ref.watch(feedsProvider);

/// Where exports go: the Download folder, which any app may write to.
typedef ExportFolder = Future<String> Function();

@Riverpod(keepAlive: true)
ExportFolder exportFolder(Ref ref) => () async {
  if (Platform.isAndroid) return '/storage/emulated/0/Download';
  final downloads = await getDownloadsDirectory();
  return downloads?.path ?? Platform.environment['HOME'] ?? '.';
};

/// Picks a file and reads it as text; `null` when cancelled. The system
/// picker, but tests.
typedef TextFilePicker = Future<String?> Function();

@Riverpod(keepAlive: true)
TextFilePicker textFilePicker(Ref ref) =>
    () async => (await openFile())?.readAsString();
