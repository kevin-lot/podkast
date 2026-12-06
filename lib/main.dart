import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'src/cast/cast_sync.dart';
import 'src/cast/google_caster.dart';
import 'src/data/cached_directory.dart';
import 'src/data/chapters_file.dart';
import 'src/data/feed_url_directory.dart';
import 'src/data/http_client.dart';
import 'src/data/itunes_search_client.dart';
import 'src/data/merged_directory.dart';
import 'src/data/podcast_index_client.dart';
import 'src/data/rss_feed.dart';
import 'src/data/typeahead_directory.dart';
import 'src/db/database.dart';
import 'src/library/backup.dart';
import 'src/library/cover_seeds.dart';
import 'src/library/download_keep_alive.dart';
import 'src/library/downloads.dart';
import 'src/library/feed_refresher.dart';
import 'src/library/feed_repository.dart';
import 'src/library/podcast_archive.dart';
import 'src/library/podcast_index_key.dart';
import 'src/library/settings.dart';
import 'src/library/subscriptions.dart';
import 'src/library/trending_store.dart';
import 'src/local/local_library.dart';
import 'src/local/local_scanner.dart';
import 'src/models/episode.dart';
import 'src/models/podcast.dart';
import 'src/playback/audio_handler.dart';
import 'src/playback/listening_history.dart';
import 'src/playback/next_preloader.dart';
import 'src/playback/playback.dart';
import 'src/playback/player_chapters.dart';
import 'src/playback/podcast_sound.dart';
import 'src/playback/queue_store.dart';
import 'src/providers/provider_scope.dart';
import 'src/providers/services.dart';
import 'src/ratings/apple_ratings.dart';
import 'src/ui/motion.dart';
import 'src/ui/root_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final settings = SharedPreferencesSettings();
  // The restore chosen in the settings, before anything reads the data.
  final restored = await applyPendingRestore(support.path, settings);
  final db = AppDatabase.open();

  final history = ListeningHistory(DatabaseProgressStore(db));
  final subscriptions = SubscriptionStore(db);
  final downloads = DownloadManager(
    db: db,
    directory: '${support.path}/downloads',
    keepAlive: Platform.isAndroid ? const AndroidDownloadKeepAlive() : null,
  );
  // The user's own Podcast Index key, entered in the settings.
  final podcastIndexKey = PodcastIndexKeyStore(const DeviceSecretStorage());
  final (coverSeeds, _) = await (
    CoverSeeds.load(db),
    Future.wait([
      downloads.load(),
      history.load(),
      podcastIndexKey.load(),
      subscriptions.load(),
    ]),
  ).wait;
  // The backup has no audio files: the newer ones have no row any more.
  if (restored) await downloads.deleteUnlisted();

  final sounds = PodcastSoundStore(settings);
  await sounds.load();
  final cache = await getApplicationCacheDirectory();
  // Downloaded episodes play from their file, so they work offline.
  Uri audioUriFor(Podcast podcast, Episode episode) =>
      downloads.localFileFor(podcast, episode) ?? episode.audioUrl;
  final playback = await initPlayback(
    audioUriFor: audioUriFor,
    history: history,
    // The next queued episode, fetched before its turn.
    preloader: NextPreloader(directory: '${cache.path}/next'),
    queueStore: DatabaseQueueStore(db),
    sounds: sounds,
    unavailableReason: _initDesktopAudioBackend(),
  );

  final library = LocalLibrary(
    db: db,
    folderPreference: SharedPreferencesFolderPreference(),
    history: history,
    onFilesGone: (audioUrls) => _unqueue(playback, audioUrls),
    permission: Platform.isAndroid
        ? AndroidAudioFilesPermission()
        : const NoPermissionNeeded(),
    scanner: LocalScanner(
      artworkCachePath: '${cache.path}/artwork',
      savedCoversPath: '${support.path}/covers',
    ),
  );
  // Shows the stored shows, then scans in the background, and again on
  // every return to the app.
  unawaited(library.init());
  library.rescanOnResume();

  // Google Cast: Android only (no Cast button elsewhere).
  final caster = GoogleCaster.create();
  if (caster is GoogleCaster) unawaited(caster.init());
  // Progress saved, and the queue carrying on, while a speaker plays.
  CastSync(caster: caster, playback: playback).start();
  final chapters = PlayerChapters(
    audioUriFor: audioUriFor,
    db: db,
    fetcher: ChaptersFileClient(),
  )..follow(playback.nowPlaying, caster: caster);

  final feeds = FeedRepository(db: db, fetcher: RssFeedClient());
  // Subscriptions older than 6 hours: now, and on every return to the app.
  FeedRefresher(feeds: feeds, subscriptions: subscriptions).start();
  final podcastIndex = PodcastIndexClient(
    credentials: () => podcastIndexKey.credentials,
  );
  // Apple ranks by popularity, Podcast Index knows more shows: both.
  final cachedDirectory = CachedPodcastDirectory(
    MergedDirectory(apple: ItunesSearchClient(), index: podcastIndex),
  );
  final directory = FeedUrlDirectory(
    TypeaheadDirectory(cachedDirectory),
    http: newHttpClient(),
  );
  runApp(
    ProviderScope(
      overrides: [
        playbackProvider.overrideWithValue(playback),
        coverSeedsProvider.overrideWithValue(coverSeeds),
        podcastIndexKeyProvider.overrideWithValue(podcastIndexKey),
        subscriptionsProvider.overrideWithValue(subscriptions),
        downloadsProvider.overrideWithValue(downloads),
        backupsProvider.overrideWithValue(
          Backups(db: db, settings: settings, supportFolder: support.path),
        ),
        archiveProvider.overrideWithValue(
          PodcastArchive(
            coversDirectory: '${support.path}/covers',
            downloads: downloads,
            tempDirectory: '${cache.path}/archive',
          ),
        ),
        feedsProvider.overrideWithValue(feeds),
        localLibraryProvider.overrideWithValue(library),
        playerChaptersProvider.overrideWithValue(chapters),
        directoryProvider.overrideWithValue(directory),
        casterProvider.overrideWithValue(caster),
        ratingsProvider.overrideWithValue(
          AppleRatings(
            db: db,
            lookup: podcastIndex,
            source: ApplePodcastsPage(),
          ),
        ),
        trendingProvider.overrideWithValue(
          TrendingStore(db: db, directory: directory),
        ),
      ],
      retry: noRetry,
      child: const PodkastApp(),
    ),
  );
}

/// just_audio has no Linux backend, so use libmpv. Returns why audio is off
/// when libmpv is missing: the app still starts.
String? _initDesktopAudioBackend() {
  try {
    JustAudioMediaKit.ensureInitialized();
    return null;
  } on Exception catch (e) {
    debugPrint('Audio backend unavailable: $e');
    return 'Audio playback needs libmpv. Install your system\'s mpv '
        'library package (e.g. mpv-libs or libmpv2).';
  }
}

/// Takes the files deleted from the podcasts folder out of the queue.
Future<void> _unqueue(Playback playback, Set<Uri> audioUrls) async {
  final queued = playback.upNext.value;
  for (var i = queued.length - 1; i >= 0; i--) {
    if (audioUrls.contains(queued[i].episode.audioUrl)) {
      await playback.removeFromQueue(i);
    }
  }
}

/// The app's root: themes and the first screen. Its services come from the
/// enclosing [ProviderScope] (see `providers/services.dart`).
class PodkastApp extends StatelessWidget {
  const PodkastApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    darkTheme: ThemeData(
      colorScheme: .fromSeed(brightness: .dark, seedColor: Colors.deepPurple),
      pageTransitionsTheme: pageTransitions,
    ),
    home: const RootScreen(),
    theme: ThemeData(
      colorScheme: .fromSeed(seedColor: Colors.deepPurple),
      pageTransitionsTheme: pageTransitions,
    ),
    title: 'Podkast',
  );
}
