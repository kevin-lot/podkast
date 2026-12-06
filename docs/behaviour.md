# Behaviour rules

The rules of some features. The comments in the code are short (1 or 2
lines), so the details are here. Update this file with the code.

## Cast (`CastSync`)

While casting, the speaker plays, not the phone. The rest of the app acts
as if it plays on the phone:

- The listening progress is saved as the speaker moves: every `saveEvery`
  of listening, and on pause. The episode then resumes there on the phone.
- The volume keys and the system volume panel set the volume of the
  speaker.
- An episode that ends on the speaker is marked as played. The next queued
  episode plays on the same speaker. With nothing queued, or a file on the
  phone next (it cannot be cast), casting ends.

## Search (`MergedDirectory`, `TypeaheadDirectory`, `FeedUrlDirectory`)

Apple ranks by popularity. Podcast Index knows more podcasts, and gives
the feed id and the description. The search asks both:

- Results whose title has the typed text come first, then the others. In
  each group: the results of Apple in their order, then the podcasts that
  only Podcast Index found.
- Nothing is cut: both lists stay whole (up to twice `max`). A show that
  only Podcast Index knows is not pushed out by Apple.
- A podcast found by both (same Apple id or same feed URL) shows once, with
  the details of Podcast Index and the id of Apple.
- When one fails (rate limit, no key, network), the other's results show
  alone, as `PartialResults`. The search fails only when both fail, with
  the error of Podcast Index.
- Trending comes from Podcast Index only.

Podcast Index and Apple match whole words only. "tout est n" does not find
"Tout est nul". While the user types, the last word is often incomplete.
So, for many words, the search also runs without the last word. It keeps
the results with a title or author word that starts with the last word,
and merges both lists. Results with the typed text come first. Put a
cache under it: the shorter query repeats while the last word grows.

Some shows are in no directory. `FeedUrlDirectory` finds them by their
address:

- A search that is one web address reads that address, and asks no
  directory. The address of a feed gives its show.
- A web page gives the show of the first RSS feed that it announces, in a
  `<link rel="alternate" type="application/rss+xml">` tag.
- An address without a scheme (`site.fr/rss`) can also be a name. So the
  search also asks the directories. The show of the address comes first.
  When the address fails, only the directory results show.
- Without a scheme, a term is an address only with a path or with two dots
  in its host. So a name such as `mr.robot` sends no request to a host.
- Relative feed links resolve on the address after the redirects.
- The show keeps the address that was asked, because a redirect can be
  temporary. A directory result with the address after the redirects is
  the same show, so it does not show.
- A Unicode domain becomes its punycode form (`xn--`).
- Answers go through the same 10-minute cache as the directories. A network
  failure or a server error (5xx) is not kept.

## Feeds (`FeedRepository`, `uniqueEpisodes`)

On each read of a feed:

- An episode is known by its feed and its identifier (`episodeIdFor`).
- Episodes in the feed are added, or updated in place. The date when one
  was first seen stays: it makes the episode "new".
- An episode gone from the feed stays, marked removed, while it is in use
  (progress, download, queue, player). Else it is deleted. When it comes
  back in the feed, the mark goes.

Identifiers of one feed are made unique, in feed order:

- The same identifier and audio file twice is one episode published twice.
  The first stays.
- A `<guid>` used again for another audio file (a bad feed): the later
  ones get `#` and the computed identifier of their file.

## Database schema (`AppDatabase.schemaVersion`)

`drift_schemas/` keeps a copy of each version. `database.steps.dart` has
one typed step for each upgrade. `test/drift/podkast/` tests each path
between versions.

- 3: the oldest version still installed (Linux, the phone).
- 4: the cache of Apple ratings.
- 5: feeds as `Podcasts` and `Episodes` rows, not XML
  (`FeedCacheImporter`); `TrendingPodcasts`.
- 6: the podcasts of the device folder as rows too (`file:` feed URLs),
  with `LocalFiles`.
- 7: the queue, the player's episode and downloads point at `Episodes`
  rows (`episode_key`), not JSON copies.
- 8: `Podcasts.seenAt`, for new episodes.
- 9: `Subscriptions` read their podcast from its `Podcasts` row, not a
  JSON copy.
- 10: `CoverColors`.
- 11: the chapters of `Episodes`: `chapters` (Podlove), `chaptersUrl`
  and `fetchedChapters` (Podcasting 2.0). The upgrade forgets the HTTP
  validators of each feed: the next read gets the whole feed, with its
  chapters, not a 304.

## Chapters (`PlayerChapters`)

An episode can have chapters from three sources. When the player loads an
episode, the first source that gives chapters wins:

1. The ID3 `CHAP` frames of the file that plays: a downloaded episode or
   a local file. They match this exact file, also when the server inserts
   ads of a different length into each download.
2. The Podcasting 2.0 chapters file (`<podcast:chapters>`, JSON).
3. The Podlove Simple Chapters of the feed (`<psc:chapters>`).

A streamed episode never uses source 1. A local file has only source 1.
On a Cast speaker, a downloaded episode does not use source 1 either: the
speaker streams the file of the server, which can have other ads.

- The chapters file is downloaded when the episode plays, not when the
  feed is read. Its chapters stay in `Episodes.fetchedChapters`: the file
  is downloaded once. A failed download or an empty file is not kept: the
  next play tries again.
- When the feed gives another chapters file URL, the kept chapters go.
- A read of the feed that changes the chapters of the episode in the
  player shows the new chapters at once.
- The ID3 tag is read in one buffer, and parsed off the UI isolate. Some
  writers put plain frame sizes in an ID3v2.4 tag, not syncsafe sizes:
  the size that ends on a frame boundary wins.
- A chapter with `"toc": false` only changes the image: it is not shown.
- With a top-level ID3 `CTOC` frame, only the chapters that it lists show,
  also through nested tables.
- Chapters without a title are not shown. Two chapters at the same start
  show as one.
- The chapters file URL must be `http` or `https`, and the file is at
  most 1 MB.

## Device folder (`LocalLibrary`, `LocalScanner`)

The podcasts of a folder of audio files are stored like online feeds:
`Podcasts` and `Episodes` rows under `file:` feed URLs, with `LocalFiles`
for what each scan read. A local show opens in the same podcast screen.

- The stored shows show at once. Then the folder is scanned: at start, on
  each return to the app, on a pull, and a show's folder when its page
  opens.
- A scan reads only new or changed files (size or modification time). It
  writes only when something changed.
- A file gone from the folder is deleted, with its progress and its place
  in the queue.
- A missing folder (card removed, permission taken back) changes nothing.
  It is reported, and the rows stay.
- Another folder forgets the rows of the old folder, but not its progress.
  Back to the old folder, the episodes resume where they were.

Layout: each subfolder of the root is one show, nested folders included.
Files directly in the root make `looseFilesTitle`. Titles, artist,
duration and cover come from the tags, else from the file and folder
names.

## Save a podcast to the device (`PodcastArchive`)

A one-off copy, made by hand when a podcast is over. Nothing syncs with
the online podcast. Saving again adds only the missing episodes: the names
are the same each time.

- Layout, read back by `LocalScanner`: `<folder>/<podcast title>/` holds
  `<yyyy-mm-dd> - <episode title>.<ext>` files, and `cover.jpg`.
- A downloaded episode is copied. The others are fetched into a temporary
  folder, then copied: a file cut short never gets into the folder.
- One at a time. A failed episode is counted, and the others go on.
- Servers limit downloads, so fetches go through a `PoliteFetcher`: a
  pause between two, and busy servers are tried again. A server that keeps
  refusing is left for this save: its other episodes fail at once.

## MP3 duration (`mp3Duration`)

`audio_metadata_reader` gives a wrong duration for CBR files whose first
frame is a LAME "Info" header at another bitrate. LAME does this at low
bitrates (56 kbit/s for a 32 kbit/s file). In order of precision:

1. A `Xing`/`Info` or `VBRI` header with a frame count: exact, CBR or VBR.
2. Else the bitrate of the first audio frame and the audio size (CBR).

## Playback service (`PodkastAudioHandler`)

The service stays in the foreground while paused. Android refuses to start
it again from the background (screen off), and without it the app has no
network. A pause from the sound of another app (audio focus), then the
resume, would leave it so. Then the next streamed episode cannot load. After a
long pause (`stopAfterPause`), `stop()` leaves the foreground.

At the end of an episode, it is marked played. With nothing queued, the
player empties, and the episode starts from the beginning when played
again. Else it stops (sleep timer at the end of the episode) or plays the
next queued episode.

The player still says "playing" when an episode ends, and loading the next
one keeps it so. On Android, the service then stays in the foreground with
its wake lock. So the queue goes on with the screen off or locked.

## Downloads in the background (`DownloadService`, `DownloadKeepAlive`)

- Android 15 cuts the network of an app in the background, for example
  when the screen is off. Without a foreground service, the downloads fail.
- The downloads run in Dart (`DownloadManager`). The Android service only
  shows "Downloading 3 episodes" and keeps the app in the foreground.
- Dart starts and stops the service (`DownloadKeepAlive`).
