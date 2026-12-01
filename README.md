# Podkast

A podcast application built with Flutter, for **Android** and **Linux**.

## Podcast sources

- **Discovery**: [Podcast Index](https://podcastindex.org) for search and
  trending shows, and Apple's [iTunes Search API](https://performance-partners.apple.com/search-api)
  for search too (no key, French catalog). Apple ranks by popularity, Podcast
  Index knows more shows: titles containing what was typed come first; in
  each group Apple's results first, then those only Podcast Index found (none
  are cut, so Apple's can't push them out); a show found by both is listed once (same Apple id or feed
  URL), with Podcast Index's details. If one fails (Apple allows about 20
  requests a minute), the other's results show alone.
- **Where it comes from**: under a podcast's header, its feed's server
  ("Feed: podcasts.nova.fr") and its audio files' ("Audio:
  audio.audiomeans.fr", with a count per server when they're spread over
  several), past measurement redirects such as Podtrac or Chartable. The
  audio server is what matters to keep the files: a big host, or the
  creator's own server, which may go.
- **Save to computer** (Linux only: a phone hasn't the room, the files
  are then moved by hand to where they're kept): the save icon on an
  online podcast's page copies every episode into the podcasts folder, under `<folder>/<podcast title>/`
  as `<yyyy-mm-dd> - <episode title>.<ext>`, with `cover.jpg`; the folder
  then lists it as a podcast of its own, kept even if its server goes. A
  one-off copy, by hand (the online podcast knows nothing of it): saving
  again adds only the episodes not there yet. It asks first (count, size,
  where, a warning when space runs short), copies episodes already
  downloaded in the app, fetches the others one at a time (through a
  temporary file: never a file cut short in the folder), 3 s apart, tries
  a busy server again (its `Retry-After`, else after 30 s, 1 min, 2 min)
  and leaves one that keeps refusing for a later save, and shows its
  progress on the page, with Stop. `lib/src/library/podcast_archive.dart`.
- **Telling results apart**: the same show is often listed under several
  feeds. Each result shows its episode count, last episode date and feed host
  ("147 episodes · 25 Nov 2026 · radiofrance-podcast.net"), and on the right
  which directories found it. Podcast Index feeds with the same title,
  episode count and last episode are exact copies (Radio France publishes
  each show at two or three URLs): only one is listed.
- **Episodes**: each show's **RSS feed**, fetched and parsed directly. The feed is the source of truth for episodes.

## Setup

1. Get a free API key and secret at <https://api.podcastindex.org/signup>.
2. Copy the template and fill it in (`podcast_index.json` is git-ignored):

   ```bash
   cp podcast_index.example.json podcast_index.json
   ```

3. Run with the credentials injected at compile time:

   ```bash
   flutter run --dart-define-from-file=podcast_index.json
   ```

> Podkast is a personal app: it is only built for and installed on my own
> devices, never published to a store. The credentials are compiled into the
> binary, which is fine as long as the builds aren't shared.
> `podcast_index.json` stays git-ignored so the secret never ends up in the
> repository.

To build and install on a connected Android phone:

```bash
flutter build apk --release --dart-define-from-file=podcast_index.json
```

```bash
flutter install --release
```

### Linux

Audio playback on Linux uses libmpv, which must be installed on the system.
Without it the app still runs, but playing an episode shows an error.

```bash
sudo dnf install mpv-libs
```

On Debian or Ubuntu, install `libmpv2` instead.

## Playback

- [just_audio](https://pub.dev/packages/just_audio) plays the audio: through
  ExoPlayer on Android, and through `just_audio_media_kit` (libmpv) on Linux.
- [audio_service](https://pub.dev/packages/audio_service) provides background
  playback and the media notification, lock-screen and headset controls on
  Android. On Linux it does nothing, so playback stays in the app.
- Audio requests send a `Podkast/<version>` User-Agent so podcast hosts can
  attribute downloads in their statistics. The header goes straight to
  ExoPlayer or mpv (`useProxyForRequestHeaders: false`), not through
  just_audio's local HTTP proxy.
- **Speed and boost, per podcast**: the speed chosen in the player, and its
  volume boost (Off, +5, +10, +15 dB, for quiet podcasts; loud passages may
  then clip), are kept for the podcast playing and applied to each of its
  episodes; others play at 1×, unboosted. The boost is Android's loudness
  enhancer on the player's audio session: Android only, and not on a Cast
  speaker. `lib/src/playback/podcast_sound.dart`.
- Listening progress is saved per episode (database) when an episode starts,
  every 5 seconds while playing, on pause, seek and episode switch, and when
  the app goes to the background. Episodes resume where you left off.
  "Played" is stored when an episode ends (or stops in its last 10 seconds);
  its whole row is then faded, buttons included. Starting it again clears
  it. At most 50 000 episodes (online and local together) keep their
  progress: beyond that, the least recently played ones are forgotten.
- Many podcast feeds and audio files are still served over plain HTTP, so
  Android allows cleartext traffic (`usesCleartextTraffic`).

## Podcasts: subscriptions, downloads, queue, sleep timer

- **One list**: the subscriptions and the folder's shows together, by
  title, as a grid of square tiles ("Podcasts" and how many in the bar;
  nothing tells them apart). A banner above it only when the folder needs
  something (access, a folder that's gone); pulling down refreshes every
  subscription and rescans the folder. 4 tiles per row in portrait, 5 in
  landscape; without artwork, the title is
  drawn on a colour derived from it. Under each tile: episodes in progress
  (◔) and left to play (a stack of music), 9+ from 10. The podcast in the
  player has a ring and a play/pause badge.
- **A podcast's colours** come from its cover (or, without one, from its
  title tile's colour): the tile's marks, and on its page the episode list
  (progress rings, play icons: in progress or not played, the tile's two
  colours), and the mini, side and full players take the colours of the
  podcast playing. In "Up next", each queued episode has its own podcast's
  (a strip on the left, its buttons). One place: `lib/src/ui/podcast_colors.dart`.
- **Subscriptions**: the search icon opens "Find podcasts"
  (trending, or search Apple and Podcast Index). Subscribing and unsubscribing happen
  on a podcast's page only. Unsubscribing deletes the podcast's downloads:
  when it has some, a confirmation shows how many and their size.
- **Browsing vs listening**: a podcast opened from "Find podcasts" lists
  its episodes for information only (no play, queue or download), subscribed
  or not. Opened from the podcast list, every action is available, even
  after unsubscribing from that page.
- **Queue marks**: in a podcast's episode list, queued episodes show a queue
  icon with their place in line (#1, #2...).
- **Search while typing**: Podcast Index (like Apple) only matches whole
  words, so "tout est n" wouldn't find "Tout est nul". With several words,
  Podkast also searches without the last (half-typed) word and keeps results
  with a title or author word starting with it; titles containing the typed
  text come first.
- **Search** waits 700 ms after the last keystroke, needs 3+ letters, and
  answers (search and trending) are cached for 10 minutes app-wide, so fast
  typing or going back and forth doesn't hammer the API.
- **Episode lists**: the play button's outline fills (a ring, clockwise) as
  the episode is listened to, from the progress saved at start then every 5 s.
  Starting an episode over another one puts that one first in the queue (to
  resume after), unless it was finished; if the started episode was queued,
  it leaves the queue. Chaining at the end of an episode and "next" don't
  requeue.
- **Mini player**: always at the bottom. It shows the last episode played,
  even after a restart, paused at its saved position; with nothing loaded it
  says so. Tap it or swipe it up to open the full player.
- **Sheets**: the full player and "Up next" slide up from the bottom and
  close by swiping them down (or pulling a list down past its top).
- **Mark as played / unplayed** in an episode's menu (⋮).
- **Settings** (tap the logo): downloads (count and space used, then the
  list) and the podcasts folder.
- **Episodes in the database**: a podcast's page shows at once what's
  stored, then refreshes in the background (see "Episodes in the database"
  below). Without network, the stored episodes stay, with an "Offline"
  banner, and downloaded ones play.
- **Listening summary** (podcast page): "12 / 98 played", a two-tone bar
  (played, in progress), time left, episodes offline, publishing rhythm and
  first year, computed by the database and updated live.
- **Downloads**: an episode's menu (⋮) downloads it to the app's private
  storage; it then plays from the file. Settings (tap the logo) → Downloads lists
  every download with the space used, to play, delete one, or delete all.
  Downloads run while the app runs, 3 at a time (the others wait, shown at
  0 %); one cut short by the app closing shows as failed and can be retried.
  - **Free space** is checked first, for one episode or many alike: the
    question comes only when the download would leave less than 1 GiB free
    (or doesn't fit). Sizes come from the feed, else the duration at
    128 kbit/s, else 50 MB (`DownloadPlan`).
- **Export and import** (Settings, "Subscriptions"): export writes the
  subscriptions as OPML, the list every podcast app reads, into Download
  (`podkast-subscriptions-<yyyy-mm-dd>.opml`; the folder's shows aren't
  subscriptions). Import reads an OPML file from any app, folders
  included, and subscribes to the podcasts not followed yet; their feeds
  are then read in the background, for artwork and episodes.
  `lib/src/library/opml.dart`, `subscriptions_transfer.dart`.
- **Selecting episodes**: a long press on an episode of a podcast's page
  starts selecting; taps then select or unselect, and a long press selects
  every episode from the one touched last to it (as listed: played ones
  left out while hidden). The bar downloads the
  selection, or marks it as played or unplayed, then selecting ends (a
  message says what was done). Back, the cross, or unselecting the last
  one ends it too. More than 9 selected: the action asks first. Not in Find
  podcasts' read-only pages; no "Download" for a podcast on the device.
- **Played episodes** can be hidden from a podcast's list: "Hide played",
  next to played / total in its summary ("Show played" brings them back).
  One choice for every podcast, kept across runs.
- **Queue**: "Play next" in an episode's menu puts it first in line (with
  nothing in the player, it plays directly); the order is then set by
  dragging in "Up next". When an episode ends, the
  next one starts. "Up next" in the full player reorders
  (drag), removes (each row's button) items, and opens like the player (from the
  bottom). Tapping one plays it now and puts the current episode first in the
  queue. An episode is never queued twice, nor while it's playing. The queue survives restarts.
- **Sleep timer** (full player): 5, 10 or 15 minutes of listening, or the end
  of the episode, then pause. "End of episode" is the same countdown set to
  the listening time left (re-synced on seeks and speed changes); it also
  stops the queue from starting the next episode.
- **Apple rating** (podcast page): "★ 4.6 (534)", the show's rating on
  Apple Podcasts France. Apple has no ratings API: it's read from the show's
  public page on podcasts.apple.com (Apple id from Podcast Index), cached
  for 3 days in the database, and simply hidden when unavailable.
- **Google Cast** (full player, Android only): the Cast button lists the
  speakers on the Wi-Fi; picking one pauses the phone and plays the episode
  there from the same position (default media receiver, via the official SDK
  through `flutter_chrome_cast`). While casting, play/pause, ±10 s and the
  seek bar drive the speaker; tapping the button again stops casting and the
  phone resumes, paused, where the speaker was. The speaker fetches the audio
  from the podcast's host itself, so episodes on the device can't be cast
  (button greyed out). No Cast button on Linux.
  - If the speaker loads the episode paused or from the start (some
    receivers ignore the request), the app seeks and plays again.
  - Progress is saved as the speaker plays (every 5 s, and on pause)
    (`CastSync`).
  - An episode ending on the speaker is marked as played, and the next
    queued one plays on the same speaker; with nothing queued, or a file on
    the phone next, casting ends.
  - Volume: a slider in the full player while casting, and the phone's
    volume keys (with the app in front) set the speaker's volume.
- **Screen off (Android)**: audio_service keeps a foreground service and a
  wake lock while playing. The next queued episode starts without going
  through "paused", so playback carries on with the screen locked or off.
  Aggressive battery savers on some phones can still kill apps: if playback
  stops with the screen off, exempt Podkast from battery optimisation.

Data lives in SQLite (drift) at `podkast.sqlite` in the app's data directory
(`~/.local/share/me.kevinlot.podkast/` on Linux), listening positions
included. `shared_preferences` only keeps the podcasts folder choice.

## Episodes in the database

Online feeds are stored as rows: `podcasts` (the show, plus the `ETag` /
`Last-Modified` of the last response and when it was read) and `episodes`.
`FeedRepository` (`lib/src/library/feed_repository.dart`) reads them and
keeps them up to date.

**When a feed is read again**

- Opening a podcast's page: shown at once from the database, then refreshed
  if it was read more than an hour ago.
- Pulling the page down: always.
- Starting the app, and each return to it: the subscriptions read more than
  6 hours ago, 4 at a time (`FeedRefresher`). Never in the background.
- Every request sends the validators of the previous response: an unchanged
  feed answers 304, with no body to download or parse.

**How an episode is identified**

- By its feed and its identifier within the feed; `feedUrl#identifier` is
  the key shared with listening progress and downloads.
- The identifier is the feed's `<guid>`. Without one, it's computed:
  `h1:` and the SHA-1 of the audio URL (scheme and host in lower case, no
  fragment, no tracking parameters such as `utm_*`) and the publication
  date. The title is left out: publishers fix typos. The prefix is
  versioned: a new rule would get a new prefix, so old identifiers can be
  told apart and converted.
- Within one read of a feed, the same identifier with the same audio file
  is one episode published twice: kept once. A `<guid>` reused for another
  file (badly made feeds) gets `#` and the computed identifier appended.
- Hosts that change the audio URL on every read, without a `<guid>`, give a
  new identifier each time: nothing can be done about it.

**How a read is merged**

- Episodes in the feed are added, or updated in place. When an episode was
  first seen is kept: it's what makes it "new".
- An episode gone from the feed is kept, marked removed, while it's in use:
  listening progress, a download, a place in the queue or in the player.
  Otherwise it's deleted. Back in the feed, it's no longer marked.
- A document that doesn't parse changes nothing.
- Feeds nobody subscribes to (browsed from Find podcasts, or unsubscribed)
  are forgotten at the next start. Listening progress and downloads stay.

**Find podcasts' "Trending"** is stored too (`trending` table,
`TrendingStore`): shown at once, even offline, then fetched again when
older than an hour. Searches stay live.

**Listening summary**

Computed by SQL over `episodes` joined with `episode_progress` and
`downloads`, as a live query: it updates when episodes, progress or
downloads change. The rhythm is the median gap between the latest 12 dated
episodes (at least 4). The same queries serve the folder on the device
(`StoredFeeds`, `lib/src/library/stored_feeds.dart`).

## Local podcasts (the podcasts folder)

Podkast also plays audio files you copy to the device (MP3, M4A/M4B, AAC,
Ogg, Opus, FLAC, WAV).

- **Folder:** `Podcasts/` in the phone's internal storage
  (`/storage/emulated/0/Podcasts`), `~/Podcasts` on Linux. Change it in the
  settings (tap the logo), or from the "Folder not found" message.
- **Layout:** each subfolder is one podcast (nested folders included). Files
  directly in the root folder are grouped under "Local files".

  ```
  Podcasts/
    Some Show/
      cover.jpg
      ep01.mp3
      ep02.mp3
    loose-episode.mp3
  ```

- **Durations:** MP3 durations are computed from the MPEG frame headers
  (`lib/src/local/mp3_duration.dart`): frame count from the Xing/Info or VBRI
  header minus LAME's encoder delay and padding, else the audio bitrate. This
  matches ffprobe, where `audio_metadata_reader` is wrong for CBR files whose
  LAME Info frame uses a different bitrate (common at 32-48 kbit/s). Other
  formats use the tags. Once an episode has been played, the duration
  measured by the player is shown.
- **Metadata:** title, artist and embedded cover come from the file tags,
  falling back to the file name. The show cover is `cover`, `folder`,
  `artwork` or `front` (`.jpg`, `.png`, `.webp`) in the folder, else the first
  embedded cover. Episodes are sorted by tag date (full dates only), then by
  file name, last first.
- **Permission:** Android asks once for "Music and audio" (`READ_MEDIA_AUDIO`,
  or storage access on Android 12 and older).
- **In the database**, like online feeds: `podcasts` and `episodes` rows
  under `file:` feed URLs, and `local_files` for each file's size,
  modification time and artist (`LocalLibrary`).
  - The stored shows are shown at once; the folder is scanned at startup,
    on each return to the app, on a pull, and a show's folder when its page
    opens.
  - A scan only reads (tags, duration, cover) the files that are new or
    whose size or modification time changed, and writes nothing when the
    folder is unchanged.
  - A file gone from the folder (deleted, renamed or moved) is deleted, with
    its listening progress and its place in the queue.
  - A missing folder (e.g. an unmounted card) changes nothing: "Folder not
    found" is shown, the rows and the progress stay.
  - Choosing another folder forgets the old folder's rows, not its progress:
    coming back to it resumes where you were.
- **Positions** are saved and resumed like online episodes.

Limits:

- On Android 13+, the audio permission doesn't cover images, so cover files
  in the folder aren't visible there: use covers embedded in the MP3 tags.

### Copying files to the phone

- **USB:** select "File transfer" in Android's USB notification, open the
  phone in GNOME Files and copy into `Podcasts/`.
- **adb:**

  ```bash
  adb push ~/Podcasts/. /sdcard/Podcasts/
  ```

- **Wireless:** [LocalSend](https://localsend.org) for one-off transfers, or
  [Syncthing](https://syncthing.net) to keep `~/Podcasts` synced with the
  phone's `Podcasts/` folder.

Then pull down on the podcast list to rescan.

## Architecture

Three layers; only the last knows about Flutter widgets.

- **Data and playback** (`data/`, `db/`, `library/`, `local/`, `playback/`,
  `cast/`, `ratings/`): plain Dart. Stores notify changes themselves
  (`ChangeNotifier`, `ValueListenable`) and are used outside the UI too: the
  audio service saves progress, the feed refresher reads subscriptions.
- **Providers** (`lib/src/providers/`, Riverpod 3 with code generation):
  - `services.dart`: one provider per service (player, stores, feeds,
    directory, Cast...). `main` creates them (some need async setup) and
    hands them to the `ProviderScope` as overrides; tests override them
    with fakes. `episodeSource(feedUrl)` picks a folder or a stored feed.
  - `feeds.dart`: what the pages show, live from the database: a
    podcast's episodes, its listening summary, its Apple rating, Trending,
    search results, and the state of the last refresh (`FeedRefresh`).
  - `state.dart`: the player's and the stores' state as values (episode in
    the player, one episode's progress or download, subscribed or not,
    Cast...). Riverpod compares values with `==`: a widget rebuilds only
    when what it reads changes.
- **UI** (`lib/src/ui/`): `ConsumerWidget`s that `ref.watch` providers and
  call services for actions (`ref.read(playbackProvider).play()`). State
  local to a screen (typed text, a drag in progress) stays in its `State`.

Adding something: a service goes in `services.dart` (overridden in `main`
and in `_pumpApp` of `test/app_test.dart`); data a screen shows goes in
`feeds.dart` or `state.dart` as a provider. After editing a provider, run
`dart run build_runner build`. Riverpod's automatic retry is off
(`noRetry`): failures show a Retry button or wait for a pull to refresh.

## Project layout

One responsibility per file; a folder per area. Tests mirror `lib/src`.

```
lib/
  main.dart                       App entry point and dependency wiring
  src/models/                     Podcast, Episode
  src/data/                       The outside world: Podcast Index
                                  (podcast_index_client), Apple search
                                  (itunes_search_client, merged_directory),
                                  RSS (rss_feed),
                                  episode identity, EpisodeSource
  src/db/database.dart            SQLite schema (drift) and its migrations
  src/db/database.steps.dart      Generated: one typed step per version
  src/db/imports/                 One-shot data imports run by migrations
  src/library/                    What's kept: feed_repository (online
                                  feeds), stored_feeds (reading them and
                                  their summary), feed_refresher,
                                  subscriptions, downloads (+ download_plan,
                                  storage_space), settings, trending_store
  src/local/                      The podcasts folder: local_library
                                  (scans -> database), local_show_store (its
                                  rows), local_scanner (+ scanned_show),
                                  audio_files_permission, folder_preference,
                                  mp3_duration
  src/playback/                   playback (the interface the UI uses),
                                  audio_handler (just_audio + audio_service),
                                  audio_player, media_item, remote_volume,
                                  sleep_timer (+ sleep_timer_control),
                                  listening_history, queue_store
  src/cast/                       caster (interface, NoCaster),
                                  google_caster (Android SDK), cast_sync
                                  (progress, queue, volume while casting)
  src/ratings/apple_ratings.dart  Apple Podcasts ratings, cached
  src/providers/                  Riverpod providers: services, feeds, state
  src/ui/                         Screens and shared widgets: library_screen
                                  (the podcast list), podcast_grid (+
                                  podcast_tile_marks), podcast_colors,
                                  settings, find podcasts...
  src/ui/player/                  Players: mini_player, side_player,
                                  player_screen (+ seek_bar, player_actions),
                                  controls (shared pieces), player_frame,
                                  cast_button, queue_screen
  src/ui/podcast/                 Podcast page: podcast_screen,
                                  podcast_header, podcast_stats,
                                  episode_tile, episode_menu, selection_bar,
                                  download_episodes
  src/ui/layout.dart              PlayerDock: bottom bar (portrait) or left
                                  column (landscape), the one breakpoint
drift_schemas/                    Snapshot of the schema at every version
test/
  support/                        Shared by tests: fakes (one file per
                                  area: network, playback, cast, local,
                                  storage), fixtures, app_harness (the whole
                                  app pumped with fakes)
  app/                            The app end to end, one file per feature
  playback/, library/, local/...  Unit tests, as in lib/src
  drift/                          Migration tests (partly generated)
  fixtures/                       Tiny MP3s (generated with ffmpeg)
  fixtures/durations/             MP3 edge cases for the duration parser
```

## Development

After changing `lib/src/db/database.dart` or a provider, regenerate the
drift and Riverpod code:

```bash
dart run build_runner build
```

### Changing the database schema

Migrations use drift's tooling, the equivalent of Liquibase or Flyway:
`drift_schemas/` holds a snapshot of the schema at every version,
`database.steps.dart` a typed step per upgrade, and `test/drift/` tests
every path between versions (an install several versions behind runs the
steps one after the other, in a transaction).

1. Edit the tables in `lib/src/db/database.dart` and bump `schemaVersion`.
2. Snapshot the new version and regenerate the steps and test helpers:

```bash
dart run drift_dev make-migrations
```

3. Write the new `fromNToM` step in `migration` (`stepByStep`). Data to
   carry over goes in a class of its own under `lib/src/db/imports/`,
   writing through the step's versioned schema (`SchemaM`), not the app's
   current tables, so it keeps working whatever later versions change.
4. Add a data test for the step in `test/drift/podkast/migration_test.dart`,
   then run the migration tests:

```bash
flutter test test/drift
```

```bash
flutter analyze
```

```bash
flutter test
```

## Roadmap

- Badges on the tiles: new episodes
- "Latest episodes" across subscriptions, search in every episode title
- Recent searches in Find podcasts
- Queue and downloads pointing at episode rows instead of JSON copies
