---
# The update of the Dart and Flutter packages, started by hand for now. The agent job is read
# only: the code of the new package versions (build_runner, tests) runs without a write token,
# and a separate job pushes the branch and opens the pull request (docs/security-audit.md,
# 7.1). Its own branch and pull request. Compile with
# `gh aw compile dependencies-github-agentic-workflow` (docs/development.md, "Dependencies").
checkout:
  # The branch of the open pull request, to add commits to it.
  fetch: ["*"]
  fetch-depth: 0
engine:
  # Claude Code's own flag: the schema has no effort key.
  args: ["--effort", "low"]
  id: claude
  model: claude-sonnet-5-5
max-turns: 80
network:
  allowed:
    - api.osv.dev
    - dart
    - defaults
on:
  # By hand only, until the repository has the ANTHROPIC_API_KEY secret. Then add the schedule
  # again: `schedule: [{cron: "0 6 * * 1"}]`, every Monday at 06:00 UTC.
  workflow_dispatch:
permissions:
  contents: read
  pull-requests: read
safe-outputs:
  create-pull-request:
    if-no-changes: ignore
    preserve-branch-name: true
    # The pub files are the subject of the pull request. The other protected files (.github/,
    # CLAUDE.md) stay blocked.
    protected-files:
      exclude: [pubspec.lock, pubspec.yaml]
      policy: blocked
    # The branch of a closed pull request is made again from main.
    recreate-ref: true
    title-prefix: "build(deps): "
  push-to-pull-request-branch:
    if-no-changes: ignore
    protected-files:
      exclude: [pubspec.lock, pubspec.yaml]
      policy: blocked
    required-title-prefix: "build(deps): "
    # The merge of main into the branch is a merge commit.
    signed-commits: false
    target: "*"
  update-pull-request:
    # A new run adds its updates to the end of the body.
    operation: append
    required-title-prefix: "build(deps): "
    target: "*"
    title: false
steps:
  - name: System packages
    run: |
      sudo apt-get --quiet=2 update
      sudo apt-get --quiet=2 install --yes libsqlite3-dev
  # The plugin of the coding rules (tools/hardening), for `mise run check`. Its repository is
  # private: a read-only deploy key, deleted at the end of the step, before the agent runs.
  - env:
      HARDENING_DEPLOY_KEY: ${{ secrets.HARDENING_DEPLOY_KEY }}
    name: Hardening
    run: |
      key_path="${RUNNER_TEMP}/hardening_deploy_key"
      trap 'rm --force "${key_path}"' EXIT
      install --mode=600 /dev/null "${key_path}"
      printf '%s\n' "${HARDENING_DEPLOY_KEY}" > "${key_path}"
      GIT_SSH_COMMAND="ssh -i ${key_path} -o IdentitiesOnly=yes" git submodule update --depth=1 --init
  - uses: jdx/mise-action@7e2b3c3d1450331892809a84e22e30e3f52c1e92 # v5.5.0
    env:
      # Install only the files of mise.lock, with their checksums.
      MISE_LOCKED: "1"
    with:
      cache_key_prefix: mise-built
timeout-minutes: 60
tools:
  # Claude Code's syntax; gh-aw adds the git commands that a pull request needs.
  bash:
    - "dart format:*"
    - "dart run build_runner:*"
    - "flutter pub:*"
    - "mise run audit"
    - "mise run check"
  edit:
---

# Update the Dart and Flutter packages

Read CLAUDE.md first and follow it. Your branch is `deps/github-agentic-workflow`.

1. Look for an open pull request of this repository whose head branch is
   `deps/github-agentic-workflow`.
   - If there is one, run `git checkout deps/github-agentic-workflow`, then
     `git merge origin/main`. You add your commits to this pull request.
   - If there is none, run `git checkout -B deps/github-agentic-workflow origin/main`.
2. Run `flutter pub upgrade`. If pubspec.lock changes, run `dart run build_runner build -d`,
   then `mise run check`. When it passes, commit with the message "build(deps): update the
   packages to their compatible versions".
   Then run `mise run audit`. Each package with an advisory and a fixed version: update it to
   that version, as in step 3.
3. Run `flutter pub outdated`. Each direct dependency or dev dependency whose "Latest" is
   above its "Resolvable" is a major update. Do them one at a time (packages of one family,
   like drift and drift_dev, or riverpod and riverpod_generator, together):
   - Change the version constraint in pubspec.yaml, then run `flutter pub get`.
   - Read the changes of the package in its source under ~/.pub-cache/hosted (CHANGELOG.md,
     renamed items) and fix the code.
   - Run `dart run build_runner build -d` when the package generates code, then
     `mise run check` until it passes. Add a test when the behaviour can change.
   - Commit with the message "build(deps): <package> <version>" and a body that tells what
     changed in the code.
   - If you cannot make the check pass, undo this package (git checkout) and go on with the
     next one.
4. If you made no commit, stop: propose nothing.
5. Write a text that lists each update, each package that you had to leave out, with the
   reason, and each advisory that `mise run audit` still shows.
   - If the pull request of step 1 is open, push your commits to it, and add the text to the
     end of its body.
   - Else, create a pull request from the branch `deps/github-agentic-workflow`, with the text
     as its body.

Never change the files under .github/, drift_schemas/ or mise-tasks/, mise.toml or
podcast_index.json.
