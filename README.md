# Podkast

A podcast app made with Flutter, for **Android** and **Linux**.

It is a personal app: it is built for my own devices only, not published in
a store.

## Features

### Find podcasts

- Search with [Podcast Index](https://podcastindex.org) and Apple's
  [iTunes Search API](https://performance-partners.apple.com/search-api)
  (French catalog). Trending shows come from Podcast Index.
- Podcast Index needs your own free key: enter it in the settings. Without
  it, search uses Apple only, and Trending asks for the key.
- Results from both are merged: titles with the typed text first, Apple's
  results first in each group. A show found by both is listed once.
- Each result shows its episode count, last episode date and feed host, and
  which directory found it. Exact copies of a feed are listed once.
- Search starts 700 ms after the last key, with 3 letters or more. The last
  word can be half typed. Answers are cached for 10 minutes.

### Podcasts

- One grid with the subscriptions and the shows of the podcasts folder,
  sorted by title. Under each tile: episodes in progress and episodes left.
  A badge counts the new episodes: those that came since the podcast's page
  was last open, not started.
- "Latest episodes" (top bar): the 100 latest episodes of all
  subscriptions, newest first.
- A podcast's colours come from its cover.
- The page of a podcast shows its episodes at once from the database, then
  reads the feed again in the background. Offline, an "Offline" banner shows.
- Under the header: the feed server and the audio server (the one that keeps
  the files), past tracking redirects such as Podtrac.
- A listening summary: played / total, time left, episodes offline,
  publishing rhythm. The Apple rating, read from the Apple Podcasts page.
- "Hide played" hides the played episodes, for every podcast.
- A podcast opened from "Find podcasts" is read only: no play, queue or
  download.

### Episodes

- Long press to select episodes. A long press during a selection selects
  every episode from the one touched last. Then download, mark as played or
  unplayed. Above 9 episodes, the app asks first.
- Downloads go to the app's storage, 3 at a time. The app checks free space
  first. They go on with the screen off: on Android, a "Downloading"
  notification shows while they run.
- The queue ("Up next"): play next, reorder by drag, remove. When an episode
  ends, the next one starts, also with the screen off. In the last 10
  minutes of an episode, the next one is fetched (unless downloaded): it
  starts without the network. Only the playing and the next episode are
  kept in the app's cache.

### Player

- Mini player at the bottom, full player as a sheet (tap or drag the mini
  player up).
- Speed (0.8 to 1.3×) and a volume boost (+5, +10, +15 dB, Android only)
  are kept for each podcast.
- Sleep timer: 5, 10, 15 minutes, or the end of the episode.
- Google Cast (Android only): plays the episode on a speaker, from the same
  position. Progress and the queue carry on while casting.
- Progress is saved every 5 seconds and on pause. Episodes resume where you
  stopped. The last 50 000 episodes keep their progress.

### Motion

- The artwork of a podcast flies from its tile in the grid to the top of
  its page, and back.
- Drag the mini player up: the full player follows the finger, its
  artwork growing under the handle. Let go past 40 % of the screen, or flick, and it opens;
  else it goes back down.
- The colours of a podcast fade in when its page opens, and from one
  podcast to the next in the player.
- When a screen opens, the tiles of the grid and the episodes come in one
  after the other (the first ten). Later ones, and those scrolled to, show
  at once.
- In "Up next", an episode added unfolds into its place; one removed folds
  away.
- A long press on an episode: the selection bar comes down over the bar of
  the page, and each check pops in.
- The rings of progress (listening, downloading) glide to their new value.
  At the end of a download, the ring gives way to a check that pops in.
- In the full player, the artwork is a little smaller in pause and springs
  back when it plays. The thumb of the seek bar glides on ±10 s.
- Between screens, the new one fades in from the right (Android 14's
  transition, on Linux too). The back gesture of Android shows the screen
  below as you swipe.
- With the Android setting "Remove animations", nothing moves: each screen
  shows its end state at once.

### Settings

- Downloads: the list, the space used, delete.
- The Podcast Index key and secret (free at
  <https://api.podcastindex.org/signup>). They stay on the device,
  encrypted with a key of the Android Keystore (the keyring on Linux), and
  are not in the app: anyone with the APK could read them there.
- Export the subscriptions as an OPML file in `Download/`, or import an OPML
  file from any podcast app.
- The podcasts folder.

### Save to computer (Linux only)

The save icon on a podcast page copies every episode into the podcasts
folder, as `<podcast>/<yyyy-mm-dd> - <title>.<ext>`, with `cover.jpg`. Use it
when a podcast is over, to keep it if its server goes away. Saving again
adds only the missing episodes. It waits 3 s between files and tries again
when a server says it is busy (HTTP 429).

## Setup

1. Get the plugin that checks the coding rules (`tool/hardening`, a git
   submodule). Its repository is private: git needs SSH access to it.

   ```bash
   git submodule update --init
   ```

2. Install the pinned Flutter, actionlint, osv-scanner, shellcheck and shfmt
   versions with [mise](https://mise.jdx.dev) (`mise.toml`):

   ```bash
   mise install
   ```

3. Run:

   ```bash
   flutter run
   ```

4. In the settings, enter your Podcast Index key (free at
   <https://api.podcastindex.org/signup>).

On Linux, the key is kept in the keyring: building needs libsecret
(`libsecret-devel` on Fedora, `libsecret-1-dev` on Debian or Ubuntu).

Build and install on an Android phone:

```bash
mise run apk
```

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

`mise run apk` builds for 64-bit ARM phones only (almost all phones today):
the APK is 24 MB instead of 66 MB. It sets the version from git (see
"Versions and releases").

To measure the app on the phone (profile mode, with DevTools):

```bash
mise run profile
```

Do not use `flutter run` directly on the phone: its build number is 1, lower
than the installed app. Android refuses this downgrade, and `flutter run`
then uninstalls the app, with all its data (subscriptions, progress,
downloads). `mise run profile` sets the build number from git, and stops when
the phone has a newer build.

On Linux, audio needs libmpv (`mpv-libs` on Fedora, `libmpv2` on Debian or
Ubuntu). Without it, the app runs but cannot play.

## Versions and releases

The version comes from git tags, written in no file:

- A commit tagged `v1.2.3` is version `1.2.3`. A later commit is
  `1.2.3-4-gabc1234` (4 commits after, then its hash), with `-dirty` when
  tracked files have changes. Before the first tag: `0.0.0`.
- The build number (Android's `versionCode`, at most 2 100 000 000) is
  made from the version: `MAJOR·10⁷ + MINOR·10⁵ + PATCH·10³ + commits since
  the tag`. `1.2.3` is `10203000`, 4 commits later `10203004`. It grows with
  every version and every commit, so the phone accepts each build as an
  update. Limits: minor and patch up to 99, up to 999 commits between two
  tags.
- The version shows at the bottom of the settings and in the User-Agent
  (`Podkast/1.2.3`).

To publish a release:

```bash
git tag v1.2.3
```

```bash
git push origin v1.2.3
```

```bash
mise run release
```

`mise run release` builds the APK on this computer, so it is signed with the
same key as the app on the phone and installs as an update. It creates the
GitHub release `v1.2.3` with `podkast-1.2.3.apk` and the list of commits
since the previous tag. Use a minor version (`1.3.0`) for features, a patch
version (`1.2.4`) for fixes.

## Local podcasts

Podkast also plays audio files on the device (MP3, M4A, AAC, Ogg, Opus,
FLAC, WAV).

- Folder: `Podcasts/` on the phone, `~/Podcasts` on Linux. Change it in
  the settings.
- Each subfolder is a podcast. Files in the root are "Local files".
- Title, artist and cover come from the tags, else from the file name. A
  `cover.jpg` (or `folder`, `artwork`, `front`) in the folder is the show
  cover. On Android 13+, use covers in the tags: the audio permission does
  not cover images.
- MP3 durations are read from the frame headers, like ffprobe.
- The folder is scanned at start, on return to the app and on a pull. Only
  new or changed files are read again. A deleted file loses its progress
  and leaves the queue.

Copy files with USB ("File transfer"), `adb push ~/Podcasts/. /sdcard/Podcasts/`,
[LocalSend](https://localsend.org) or [Syncthing](https://syncthing.net).

## How data is kept

All data is in SQLite (drift), in `podkast.sqlite` in the app's data folder
(`~/.local/share/me.kevinlot.podkast/` on Linux).

- **Feeds** are rows: `podcasts` and `episodes`. A page shows them at once.
  A feed is read again when its page opens (if older than 1 hour), on a
  pull, and at start for subscriptions older than 6 hours. Requests send
  `ETag` / `Last-Modified`: an unchanged feed costs a 304.
- **An episode's key** is `feedUrl#id`. The id is the feed's `<guid>`, else
  `h1:` + a SHA-1 of the audio URL and the date. Progress, downloads and the
  queue use this key.
- **Merging a feed**: new episodes are added, others updated. An episode gone
  from the feed is kept while it is in use (progress, download, queue,
  player), else deleted.
- **Subscriptions, the queue, the player's episode and downloads** point at
  `podcasts` and `episodes` rows, so they show the feed's current title and
  artwork. These rows stay while they are pointed at, even after
  unsubscribing or choosing another folder.
- Feeds nobody subscribes to are deleted at the next start, except rows in
  use.
- `podcasts.seen_at` is when a podcast's page was last open: episodes
  first seen after it are new.
- `shared_preferences` keeps small choices: the folder, "Hide played", the
  speed and boost of each podcast.

## Architecture

Three layers. Only the last one knows Flutter widgets.

- **Data and playback** (`data/`, `db/`, `library/`, `local/`, `playback/`,
  `cast/`, `ratings/`): plain Dart. Stores tell their changes with
  `ChangeNotifier` or `ValueListenable`.
- **Providers** (`lib/src/providers/`, Riverpod 3 with code generation):
  - `services.dart`: one provider per service. `main` creates them; tests
    replace them with fakes.
  - `feeds.dart`: what pages show, live from the database.
  - `state.dart`: the player's and stores' state as values. A widget
    rebuilds only when its value changes.
- **UI** (`lib/src/ui/`): widgets that watch providers and call services.

Riverpod's automatic retry is off: a failure shows a Retry button.

```
lib/
  main.dart            Entry point, creates the services
  src/models/          Podcast, Episode
  src/data/            Podcast Index, Apple search, RSS, episode identity
  src/db/              SQLite schema, migrations, migration data imports
  src/library/         Feeds, subscriptions, downloads, OPML, settings
  src/local/           The podcasts folder: scan, tags, MP3 durations
  src/playback/        Player, queue, progress, sleep timer, speed and boost
  src/cast/            Google Cast
  src/ratings/         Apple ratings
  src/providers/       Riverpod providers
  src/ui/              Screens; player/ and podcast/ for their parts
drift_schemas/         The schema at every version
test/                  Same layout as lib/src; app/ tests the whole app
```

## Development

Regenerate drift and Riverpod code after changing the database or a
provider:

```bash
dart run build_runner build -d
```

GitHub Actions checks the workflows (actionlint), the shell scripts
(shellcheck, shfmt) and the format, then runs `flutter analyze` and the tests on
every push (`.github/workflows/ci.yml`). Locally, the same checks:

```bash
mise run check
```

`flutter analyze` also checks the coding rules with the hardening plugin
(`tool/hardening/README.md`): named arguments in alphabetical order, and
comments of 1 or 2 lines. Its CI checkout uses the read-only deploy key
`HARDENING_DEPLOY_KEY`. To sort the named arguments of all the files:

```bash
dart pub get --directory=tool/hardening/dart
```

```bash
dart tool/hardening/dart/bin/sort_arguments.dart lib test
```

### Dependencies

The workflow
`.github/workflows/dependencies-github-agentic-workflow.md` (GitHub Agentic
Workflows) updates the Dart and Flutter packages with Claude (Sonnet 5.5,
low effort). It runs `flutter pub upgrade`, then each major version one by
one, with `mise run check` after each. It adds its commits to its open pull
request (branch `deps/github-agentic-workflow`), or opens one; nothing when
all is up to date. Read the pull request like any other: the CI runs on it.
Flutter itself is not updated: change it in `mise.toml`.

The agent job has no write token: the code of the new package versions
(`build_runner`, the tests) cannot push to `main`. A separate job pushes the
branch and opens the pull request. This matters because nothing protects
`main` in a private repository on GitHub Free (`spec/security-audit.md`,
7.1).

Start it by hand: *Actions → Update the Dart and Flutter packages → Run
workflow*. Its schedule is paused (see below). After a change to the `.md`
file, compile it with the `gh aw` extension, and commit the two files:

```bash
gh extension install github/gh-aw
```

```bash
gh aw compile dependencies-github-agentic-workflow
```

Do not edit `dependencies-github-agentic-workflow.lock.yml`: `gh aw compile`
writes it.

The `audit` job of the CI looks for the known advisories of the packages
in `pubspec.lock` on every push: a new advisory makes the CI red. The
dependency agent runs it too, when it runs, and updates the packages that
have a fixed version. Locally:

```bash
mise run audit
```

When an advisory has no fix, or does not touch Podkast, accept it in
`osv-scanner.toml`, with the reason:

```toml
[[IgnoredVulns]]
id = "GHSA-xxxx-xxxx-xxxx"
reason = "<package>, no fixed version. <Why it does not touch Podkast.>"
```

The schedule of the dependency agent is paused: the repository has no
`ANTHROPIC_API_KEY` secret yet, so it starts only by hand. To turn the
schedule on, do these steps one time, in this order:

1. Create an API key in the Anthropic Console
   (<https://console.anthropic.com/settings/keys>).
2. Give it to the repository. The command reads the key from the keyboard
   and does not show it:

   ```bash
   gh secret set ANTHROPIC_API_KEY
   ```

3. Add the schedule again in the `.md` file: its comment under `on:` gives
   the line. Then compile it (see above) and commit the two files.

The pull requests of the dependency agent are made with the default GitHub
token: they do not start the CI. Start it by hand on the pull request.

### Changing the database schema

`drift_schemas/` keeps the schema of every version, `database.steps.dart` one
typed step per upgrade, and `test/drift/` tests every upgrade path.

1. Change the tables in `lib/src/db/database.dart` and increase
   `schemaVersion`.
2. Save the new version and regenerate the steps:

   ```bash
   dart run drift_dev make-migrations
   ```

3. Write the `fromNToM` step. Data to copy goes in a class in
   `lib/src/db/imports/` that writes with the versioned schema (`SchemaM`).
4. Add a data test in `test/drift/podkast/migration_test.dart`, then run
   `flutter test test/drift`.

## Roadmap

- Search in episode titles
- Recent searches in Find podcasts
