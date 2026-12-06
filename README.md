# Podkast

A podcast app made with Flutter, for **Android** and **Linux**.

It is a personal app: it is built for my own devices only, not published in
a store.

## Features

- Search with Podcast Index and Apple, and follow podcasts in one grid.
- Plays the audio files of a folder on the device as podcasts too.
- Downloads, a queue that goes on with the screen off, a sleep timer.
- Speed and volume boost for each podcast, and Google Cast on Android.
- Chapters, from the feed or from the MP3 file.
- Progress saved every 5 seconds, a full backup, OPML import and export.

All the features: [docs/features.md](docs/features.md).

## Setup

1. Get the plugin that checks the coding rules (`tools/hardening`, a
   git submodule). Its repository is private: git needs SSH access to it.

   ```bash
   git submodule update --init
   ```

2. Install the pinned tools with [mise](https://mise.jdx.dev)
   (`mise.toml`):

   ```bash
   mise install
   ```

3. Run on Linux:

   ```bash
   flutter run
   ```

4. In the settings, enter your Podcast Index key (free at
   <https://api.podcastindex.org/signup>).

On Linux, building needs libsecret (`libsecret-devel` on Fedora,
`libsecret-1-dev` on Debian or Ubuntu). Audio needs libmpv (`mpv-libs` on
Fedora, `libmpv2` on Debian or Ubuntu).

The tasks under `local:` run only on your computer: they need the phone or
the signing key of your computer. The CI runs only `mise run check` and
`mise run audit` ([docs/development.md](docs/development.md)).

Build and install on an Android phone:

```bash
mise run local:deploy-apk
```

The task installs the APK as an update when one phone is ready, so the app
keeps its data. Without one phone ready (none, more than one, or debugging
not allowed), it only builds and tells why.

To measure the app on the phone (profile mode, with DevTools):

```bash
mise run local:run-profile
```

Do not use `flutter run` on the phone: its build number is 1, so it
uninstalls the app and all its data. The tasks set the build number from git
([docs/releases.md](docs/releases.md)).

## Docs

- [Architecture and data](docs/architecture.md)
- [Behaviour rules](docs/behaviour.md)
- [Development: checks, dependencies, schema](docs/development.md)
- [Features](docs/features.md)
- [Notifications](docs/notifications.md)
- [Security audit](docs/security-audit.md)
- [Versions and releases](docs/releases.md)
