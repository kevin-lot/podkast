# 0001. A backup is one SQLite file, restored at the next start

- Date: 2026-12-06
- Status: proposed
- Pull request: [#11](https://github.com/kevin-lot/podkast/pull/11)

## Context

OPML keeps only the subscriptions. It is the format to change to another
app. The progress, the queue and the choices were in no file. When the app
is uninstalled, Android deletes them. A lost signing key forces an
uninstall.

## Decision

### The file

- One SQLite file, `podkast-backup-<yyyy-mm-dd>.sqlite`, in `Download/`.
- `VACUUM INTO` copies the open database. The copy is consistent, also
  while the player saves progress.
- The app builds the file in its own folder, then copies it to
  `Download/`. Thus `Download/` never gets a half-written file.
- When the name is not free, the app adds `-2`, `-3`. Android does not let
  a new install replace a file of the old install.
- A table `podkast_backup` keeps the format of the file and the choices of
  `shared_preferences`, as JSON.
- The Podcast Index key stays out. It is a secret, and the file is in a
  folder that other apps can read.
- The audio files stay out. At the next start, the downloads with no file
  leave the list.

### The restore

1. The app checks the file. It refuses a file that is not a backup. It
   refuses a newer format or a newer database schema. It refuses a damaged
   file: `PRAGMA quick_check` fails, or the choices have a wrong type. It
   refuses a trigger or a view: Podkast has none, and they would run in
   the app. The check runs in an isolate, so the screen does not stop.
2. The user confirms.
3. The app copies the file to its support folder. Then the player stops,
   and the app closes.
4. At the next start, the app puts the file in place of the database.
   Then it writes the choices. Drift upgrades an older schema.
   - When the podcasts folder of the backup does not exist here, the
     folder of this device stays. The default `Podcasts/` folder always
     stays: without a permission, it can look missing.
   - The app deletes the downloaded files that no row lists.
5. If this step fails, the app deletes the copy and keeps the current
   data. Any error counts, so a bad file cannot stop each start.

## Other options

| Option | Why not |
|---|---|
| Reload the data without a close | Each store and the player keep data in memory. A half-reloaded state can lose data. |
| JSON of each table | More code for each table, and a new column needs new code. SQLite and Drift already know the schema. |
| Android Auto Backup | It depends on a Google account, and it does not help on Linux. |
| A ZIP with the database and a JSON file | One more format to read. The SQLite file can keep its own metadata. |

## Consequences

- A change of the schema needs no change of the backup: Drift upgrades the
  restored file.
- A change that an older app cannot read increases `backupFormat`.
- A new secret must not go in `shared_preferences`, or it goes in the
  backup.
