# Podkast: notes for Claude

## Tools

- Tool versions are pinned in `mise.toml` (Flutter, and Dart with it).
  Run `mise install` to set them up. The CI installs the same versions with
  `jdx/mise-action`. To upgrade Flutter, change `mise.toml` only.

## Commands

- Release build (the API key comes from the git-ignored file):
  `flutter build apk --release --dart-define-from-file=podcast_index.json`
- Install on the phone: `adb install -r build/app/outputs/flutter-apk/app-release.apk`
- Code generation (drift, Riverpod): `dart run build_runner build -d`
- Schema change: see "Changing the database schema" in the README.

## Conventions

- Tests next to each change; `flutter analyze` must stay clean.
- UI text in simple English.
