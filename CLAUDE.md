# Podkast: notes for Claude

Commands live in the README, the one reference: "Setup" (tools, build,
install on the phone) and "Development" (code generation, checks, schema
changes). Don't copy them here.

## Rules

- Tool versions come from `mise.toml` only (local and CI): to upgrade
  Flutter, change it there.
- Every release build passes `--dart-define-from-file=podcast_index.json`:
  without it, podcast search is broken. Never print that file.

## Conventions

- Tests next to each change; `flutter analyze` must stay clean.
- UI text in simple English.
