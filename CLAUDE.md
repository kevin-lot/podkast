# Podkast: notes for Claude

Commands live in the README, the one reference: "Setup" (tools, build,
install on the phone) and "Development" (code generation, checks, schema
changes). Don't copy them here.

## Specs

`spec/` keeps the explanations and the decisions that the code does not
show. Read the file before changing its subject; update it with the code.

- `spec/notifications.md`: the Android notification channels, their
  importance, and why.
- `spec/security-audit.md`: the security audit, its findings and their
  fixes.

## Rules

- Tool versions come from `mise.toml` only (local and CI): to upgrade
  Flutter, change it there.
- Build the APK with `mise run apk` only: it sets the version from git.
- No secret in the app or the repository: the user enters the Podcast
  Index key in the settings (`PodcastIndexKeyStore`). The old
  `podcast_index.json` may still be on the computer: never print it, never
  commit it.
- Releases: a tag `v<version>` (minor for features, patch for fixes), then
  `mise run release` (README, "Versions and releases"). Tag, push and
  release only when the user asks.
- `dependencies-github-agentic-workflow.md` is the source of its
  `.lock.yml`: change the `.md`, then run
  `gh aw compile dependencies-github-agentic-workflow`. Never edit the
  `.lock.yml`.

## Conventions

- Tests next to each change; `flutter analyze` must stay clean.
- UI text in simple English.
