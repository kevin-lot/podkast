# 0002. Show the chapters of an episode, from the best of three sources

- Date: 2026-12-06
- Status: accepted
- Pull request: [#10](https://github.com/kevin-lot/podkast/pull/10)

## Context

Many podcasts divide their episodes into chapters. Podkast did not read
them. The user cannot see the subject of the current part, and cannot go
to a part.

Chapters come from three sources:

| Source | Where | Format |
|---|---|---|
| Podcasting 2.0 | `<podcast:chapters>` in the feed item | A JSON file at a URL |
| Podlove Simple Chapters | `<psc:chapters>` in the feed item | XML, in the feed |
| ID3v2 | `CHAP` and `CTOC` frames | Bytes, in the MP3 file |

An episode can have more than one source. The sources can give different
chapters. Some servers insert ads into each download ("dynamic ad
insertion"). Then the times of the feed do not match the file.

`audio_metadata_reader` reads only the chapters of MP4 files. It does not
read the ID3 chapters.

## Decision

### Order of the sources

When the player loads an episode, the first source with chapters wins:

1. ID3, when the episode plays from a file: a download or a local file.
2. Podcasting 2.0.
3. Podlove.

The ID3 chapters are in the file that plays. Their times match this file,
also with inserted ads. The Podcasting 2.0 file comes before Podlove.
It is the current standard of the podcast hosts.

### Data

- Schema 11 adds three columns to `Episodes`:
  - `chapters`: the Podlove chapters, as JSON.
  - `chaptersUrl`: the URL of the Podcasting 2.0 file.
  - `fetchedChapters`: the chapters of that file, after the download.
- The app downloads the chapters file when the episode plays, one time.
  A failed download is not kept.
- The upgrade forgets the HTTP validators of the feeds. The next read gets
  each feed in full, with its chapters.
- The app reads the ID3 chapters from the file when the episode plays. The
  database does not keep them.

### Parser of ID3 chapters

A small parser reads the ID3v2.3 and ID3v2.4 tag at the start of the MP3
file. It is in `lib/src/local/id3_chapters.dart`, next to `mp3_duration.dart`.

### User interface

- The full player shows the title of the current chapter over the seek
  bar.
- A tap on the title opens the list of chapters in a sheet.
- A tap on a chapter seeks to its start, on the phone or on the Cast
  speaker.

## Other options

| Option | Why not |
|---|---|
| Podcasting 2.0 first, also for a downloaded file | The times can be wrong with inserted ads. |
| Download the chapters file when the feed is read | One request for each episode of each feed. Most episodes never play. |
| Read the ID3 chapters at the scan of the folder, and keep them | A new table for data that is fast to read again. Downloads have no scan. |
| Read ID3 chapters of a streamed episode with an HTTP range request | One more request for each play. The feed sources cover most streams. |
| `audio_metadata_reader` | It does not read ID3 chapters. |
| Show the chapter images and links | More data and more UI. Not necessary for the first version. |

## Consequences

- An episode with chapters shows them in the full player. Without
  chapters, the player does not change.
- A new chapter source goes into `PlayerChapters.load`, at its place in
  the order. Update `docs/behaviour.md`, "Chapters".
- A data change in `Episodes` from the feed also compares the chapters.
- The chapters file follows the limits of the other downloads: `http` or
  `https` only, a timeout, at most 1 MB.
