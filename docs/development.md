# Development

Regenerate drift and Riverpod code after changing the database or a
provider:

```bash
dart run build_runner build -d
```

GitHub Actions checks the workflows (actionlint), the shell scripts
(shellcheck, shfmt) and the format, then runs `mise run hardening:check`
(`flutter analyze`, ktlint and the repository rules) and the tests on every
push (`.github/workflows/ci.yml`). Locally, the same checks:

```bash
mise run check
```

`flutter analyze` also checks the coding rules with the plugin of
Hardening (`tools/hardening`, a git submodule): for example the named
arguments in alphabetical order, and comments of 1 or 2 lines. Its CI
checkout uses the read-only deploy key `HARDENING_DEPLOY_KEY`.

`mise run hardening:check` also checks the repository rules of Hardening
(the lock of the tools, the Gradle checksum, the workflows). To apply its
automatic fixes, to all the files or to some files:

```bash
mise run hardening:fix
```

```bash
mise run hardening:fix -- lib/main.dart
```

After a change of Hardening, move the submodule and write the managed
files, then lock the tools again:

```bash
mise run hardening:update
```

```bash
mise lock --platform linux-x64
```

## Dependencies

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
`main` in a private repository on GitHub Free (`security-audit.md`,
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

## Changing the database schema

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
