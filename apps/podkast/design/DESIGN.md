# Podkast design

How Podkast is built, why, and what comes next. For the developers and the
agents. Read the file of a subject before you change it, and update it with
the code. The workspace, the checks, the dependencies and the releases are
in the design of the root (`design/DESIGN.md`).

- [Architecture](architecture.md): the layers, the folders, and how data is
  kept.
- [Database schema history](database-schema.md): what each version of the
  schema added.
- [Development](development.md): code generation, schema changes.
- [Notifications](notifications.md): the Android notification channels,
  their importance, and why.
- [Roadmap](roadmap.md): what comes next.

## Features

One behaviour in each file, with its rules and examples.

- [Cast](feature/cast.md)
- [Chapters](feature/chapters.md)
- [Device folder](feature/device-folder.md)
- [Downloads in the background](feature/background-downloads.md)
- [Feeds](feature/feeds.md)
- [Full player opening](feature/full-player-opening.md)
- [MP3 duration](feature/mp3-duration.md)
- [Playback service](feature/playback-service.md)
- [Save a podcast to the device](feature/save-to-device.md)
- [Search](feature/search.md)

## Decisions

- [0001. A backup is one SQLite file, restored at the next start](decision/0001-backup.md)
- [0002. Show the chapters of an episode, from the best of three sources](decision/0002-chapters.md)
- [0003. Search for a show by the address of its feed](decision/0003-search-by-feed-address.md) (rejected)
- [0004. Android is the only platform](decision/0004-android-only.md)
- [0005. Android 15 is the minimum version](decision/0005-android-15-minimum.md)
