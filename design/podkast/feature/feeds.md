# Feeds
- Date: 2026-12-07
- Status: accepted

## Context
A feed changes at each read: episodes come, change and go. Some feeds are
bad and use one identifier for many audio files. The progress, the
downloads and the queue must stay right. `FeedRepository` and
`uniqueEpisodes` do this.

## Feature

### On each read of a feed
- An episode is known by its feed and its identifier (`episodeIdFor`).
- An episode in the feed is added, or updated in place.
- The date when the app first saw an episode stays. This date makes the
  episode "new".
- An episode gone from the feed stays while it is in use, marked removed.
  "In use" means a progress, a download, a place in the queue, or the
  player.
- An episode gone from the feed and not in use is deleted.
- When a removed episode comes back in the feed, the mark goes.

### Unique identifiers in one feed
Identifiers are made unique in the order of the feed:

- The same identifier and the same audio file twice is one episode
  published twice. The first stays.
- A `<guid>` used again for another audio file is a bad feed. The later
  episodes get `#` and the computed identifier of their file.

## Examples
- Good: an episode in the queue goes from the feed. It stays in the queue,
  marked removed.
- Good: a feed gives the guid "1" to two different audio files. Both
  episodes show, and each keeps its progress.
- Bad: a read of the feed resets the "new" date of an old episode, and the
  episode shows as new again.
