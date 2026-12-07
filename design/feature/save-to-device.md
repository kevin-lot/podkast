# Save a podcast to the device
- Date: 2026-12-07
- Status: accepted

## Context
A podcast can go from the internet when it is over. The user makes a copy
by hand, to keep it. `PodcastArchive` does this.

## Feature
- The copy is made once. Nothing syncs with the online podcast.
- Before the save, a dialog shows the number of episodes and their size.
  When the phone has too little free space, it says so, and the button
  becomes "Save anyway".
- Saving again adds only the missing episodes: the names are the same each
  time.
- The layout is read back by `LocalScanner`:
  - `<folder>/<podcast title>/` holds the episodes and `cover.jpg`;
  - each episode is `<yyyy-mm-dd> - <episode title>.<ext>`.
- A downloaded episode is copied.
- The other episodes are fetched into a temporary folder, then copied. So
  a file cut short never gets into the folder.
- The episodes are saved one at a time. A failed episode is counted, and
  the others go on.
- Servers limit downloads, so fetches go through a `PoliteFetcher`:
  - a pause between two fetches;
  - a busy server is tried again;
  - a server that keeps refusing is left for this save: its other episodes
    fail at once.

## Examples
- Good: the user saves a podcast, then saves it again after one new
  episode. Only the new episode is fetched.
- Good: the network stops during a fetch. No part of the file is in the
  folder, and the next save fetches it again.
- Bad: a server refuses all fetches, and the save tries each of its 300
  episodes before it ends.
