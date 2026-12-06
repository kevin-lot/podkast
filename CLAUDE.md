@tools/hardening/rules/index.md

# Podkast: notes for Claude

Commands live in two places, the one reference for each: the README "Setup"
(tools, build, install on the phone) and `docs/development.md` (code
generation, checks, dependencies, schema changes). Don't copy them here.

## Scope

- Android (the user's phone) is the target. Linux is only a test
  platform: when a feature cannot run on Linux, hide it there.
- Prefer the best Android solution (for example the native Google Cast
  SDK). Do not add a workaround only for Linux.
- No HTTP server on the phone (for example to cast local files).
- A Play Store release for a few people is not decided: ask before you
  plan for it or for other platforms.

## Docs

`docs/` keeps the explanations and the decisions that the code does not
show. Read the file before changing its subject; update it with the code.

- `docs/architecture.md`: the layers, the folders, and how data is kept.
- `docs/behaviour.md`: the rules of some features (Cast, search, feeds,
  schema history, chapters, device folder, playback service), too long for
  a comment.
- `docs/development.md`: checks, dependencies, database schema changes.
- `docs/features.md`: what the app does, screen by screen.
- `docs/notifications.md`: the Android notification channels, their
  importance, and why.
- `docs/releases.md`: versions from git tags, build numbers, releases.
- `docs/security-audit.md`: the security audit, its findings and their
  fixes.

## Rules

- Tool versions come from `mise.toml` only (local and CI): to upgrade
  Flutter, change it there, then run `mise lock --platform linux-x64`: the
  CI installs only the versions of `mise.lock`.
- Build the APK with `mise run local:deploy-apk` only: it sets the version
  from git. It also installs the APK on the phone when one is ready: run it
  only when the user asks for an install.
- On the phone, use `mise run local:deploy-apk` or
  `mise run local:run-profile`. Never run `flutter run` or
  `flutter install` directly: a lower build number makes flutter uninstall
  the app, and its data is lost.
- No secret in the app or the repository: the user enters the Podcast
  Index key in the settings (`PodcastIndexKeyStore`). The old
  `podcast_index.json` may still be on the computer: never print it, never
  commit it.
- Releases: a tag `v<version>` (minor for features, patch for fixes), then
  `mise run local:create-release` (`docs/releases.md`). Tag, push and
  release only when the user asks.
- `dependencies-github-agentic-workflow.md` is the source of its
  `.lock.yml`: change the `.md`, then run
  `gh aw compile dependencies-github-agentic-workflow`. Never edit the
  `.lock.yml`.

## Memory

The memory of this project is in `.memory/`, at the root of the main checkout. Git ignores it.

@.memory/MEMORY.md

- Write each memory about this project in `.memory/`, not in the memory of the session.
- In a worktree, use the `.memory/` of the main checkout: `$(git rev-parse --git-common-dir)/..`.
- Do not write a memory about this project in the memory of another project.

## Conventions

- Tests next to each change; `flutter analyze` must stay clean.
- UI text in simple English.
