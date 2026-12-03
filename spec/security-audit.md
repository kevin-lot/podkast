# Security audit

Started on 2026-12-03. One section for each part of the plan. Severity:
critical, high, medium, low, info.

## Part 2: data from the network

The attacker controls a feed, or a server that a feed points to. Podkast
reads feeds from any server.

### Checked and safe

- **XML external entities (XXE)**: the `xml` package does not read
  external entities. `<!ENTITY x SYSTEM "file:///etc/hostname">` gives the
  text `&x;`.
- **Entity expansion ("billion laughs")**: internal entities are not
  expanded. 10 levels of 10 entities give 4 characters, in 0 ms.
- **Deep nesting**: 200 000 nested elements parse in 0.4 s, with no stack
  overflow.
- **File names from feed data**: `safeFileName` removes `/`, `\` and the
  other separators, and the trailing dots: `..` becomes `Untitled`. The
  downloads and the next-episode files use a SHA-1 name. The audio
  extension comes from a fixed list.
- **OPML import**: only `http` and `https` feed URLs are kept.
- **Apple rating page**: a fixed `https` host, and a regular expression
  with a number in it.
- **Episode and podcast descriptions**: shown as plain text, never as HTML.
- **Episode and podcast links**: stored, never opened.
- **Tag and MP3 duration readers**: 400 broken MP3 files (random bytes,
  cut files): no crash. See finding 5 for the speed.

### Findings

#### 1. No HTTP timeout (medium, fixed)

- **Where**: all the HTTP requests: feeds (`RssFeedClient`), search,
  Apple ratings, downloads, the next-episode fetch, "Save to computer".
- **Scenario**: a server accepts the connection, then sends nothing. The
  request waits for ever:
  - a feed refresh keeps one of its slots: the other subscriptions in its
    queue are not refreshed;
  - a download stays "running", with its foreground service, until
    Android stops it (6 hours a day).
- **Fix**: `newHttpClient()` (`lib/src/data/http_client.dart`), the
  default client of every service: a server silent for 30 s (to connect,
  to answer, or in the body) stops the request with a `TimeoutException`.
  "Save to computer" then tries again, as for a dropped connection.

#### 2. No size limit (medium, fixed)

- **Where**:
  - feeds: `response.bodyBytes` keeps the whole body in memory;
  - downloads: the free-space check uses `Content-Length`, then the body
    is written with no limit;
  - the next-episode fetch: no limit.
- **Scenario**: a feed of several GB, or with no end, stops the app (out
  of memory). An audio server that sends more than its `Content-Length`,
  or no `Content-Length`, fills the storage of the phone.
- **Fix**: `limitedTo` and `bytesUpTo` (`http_client.dart`) stop a body
  past its `Content-Length` (a server that sends more than it said), or
  past a maximum: 50 MB for a feed, 2 GB for an audio file (downloads,
  next episode, "Save to computer"). The download then fails, with no
  file left. Limit: a server with no `Content-Length` can still send up
  to 2 GB.

#### 3. A bad duration stops the refresh of other feeds (medium, fixed)

- **Where**: `parseItunesDuration` (`rss_feed.dart`), and
  `FeedRepository._refreshEach`, which catches only `Exception`.
- **Scenario**: `<itunes:duration>NaN</itunes:duration>` or `Infinity`
  throws `UnsupportedError` (an `Error`, not an `Exception`):
  - the feed is not read;
  - the error leaves the refresh worker: the other subscriptions in its
    queue are not refreshed.

  A very large number (`99999999999999999999`) gives a negative duration.
  This can come from a broken feed, not only from an attacker.
- **Fix**: `parseItunesDuration` keeps only finite durations up to 1 000
  hours, else null. Tested with `NaN`, `Infinity` and huge numbers.

#### 4. A feed can give any URL scheme (low, fixed)

- **Where**: `_uri` in `rss_feed.dart` keeps any URL with a scheme, for
  the audio, the artwork and the links.
- **Scenario**: a remote feed gives `file:///…`, `data:`, `ytdl://` or
  `javascript:`:
  - the player opens a local file. On Linux, mpv accepts `file`, `data`,
    `tcp`, `udp`, `rtp` (media_kit's list) and maybe its `ytdl` hook if
    yt-dlp is installed (not checked);
  - the artwork shows any local image of the computer or phone. Only the
    user sees it: nothing is sent.

  The links are never opened: `javascript:` has no effect.
- **Fix**: `_uri` keeps only `http` and `https` URLs, as the OPML import
  does: an episode with another audio URL is skipped, another artwork is
  dropped. Local podcasts make their own `file:` URLs and do not use
  `_uri`.

#### 5. Slow reading of broken ID3 tags (low)

- **Where**: `audio_metadata_reader` 1.8.1, called by the scan of the
  podcasts folder.
- **Scenario**: some broken files of 200 to 4 000 bytes take 0.5 s to
  7 s to read (`readMetadata` then throws). Such files can come from a
  feed, with "Save to computer". The scan runs in its own isolate: the UI
  does not stop, but a folder with many such files scans slowly.
- **Fix**: none in Podkast for now. To report to the package, with a
  sample file.

#### 6. Redirects and local addresses (info)

- The `http` package follows up to 5 redirects, also from `https` to
  `http`. A feed can point to an address of the local network
  (`192.168.x.x`): Podkast then sends a GET request there, and its answer
  is not sent to the attacker.
- See part 3 (network), with `usesCleartextTraffic`.

### Not covered

- The JSON of Podcast Index and of the iTunes Search API: fixed `https`
  hosts.
- Image decoding: `Artwork` decodes at the display size.
