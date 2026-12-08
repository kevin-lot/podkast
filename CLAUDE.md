<!-- >>> hardening -->
Load the skill `/hardening` before you change code, and follow its last step when the change is done.
<!-- <<< hardening -->

# Podkast: notes for Claude

Commands live in two places, the one reference for each: the README "Setup"
(tools, build, install on the phone) and the development file of `design/`
(code generation, checks, dependencies, schema changes). Don't copy them
here.

## Scope

- Android (the user's phone) is the only platform
  ([decision 0004](design/decision/0004-android-only.md)). The tests run
  on the computer, with fakes for the Android services.
- Prefer the best Android solution (for example the native Google Cast
  SDK).
- No HTTP server on the phone (for example to cast local files).
- A Play Store release for a few people is not decided: ask before you
  plan for it or for other platforms.

## Design

The design, the features and the decisions: [design/DESIGN.md](design/DESIGN.md).
Read the file of a subject before you change it; update it with the code.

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
  `mise run local:create-release` (releases file of `design/`). Tag, push and
  release only when the user asks.
- `dependencies-github-agentic-workflow.md` is the source of its
  `.lock.yml`: change the `.md`, then run
  `gh aw compile dependencies-github-agentic-workflow`. Never edit the
  `.lock.yml`.

## Memory

The memory of this project is in `.memory/`, at the root of the main
checkout. Git ignores it.

@.memory/MEMORY.md

- Write each memory about this project in `.memory/`, not in the memory of
  the session.
- In a worktree, use the `.memory/` of the main checkout:
  `$(git rev-parse --git-common-dir)/..`.
- Do not write a memory about this project in the memory of another project.

## Conventions

- Tests next to each change; `flutter analyze` must stay clean.
- No `else` at all, stricter than the Hardening rule: also not in an `if`
  that gives a value. Use a guard clause, a conditional expression or a
  `switch`. Comments say "or" or "if not". Generated code is excluded.
- UI text in simple English.
