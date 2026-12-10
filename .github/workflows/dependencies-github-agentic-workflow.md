---
# The update of the Dart and Flutter packages, each Monday. The agent job is read
# only: the code of the new package versions (build_runner, tests) runs without a write token,
# and a separate job pushes the branch and opens the pull request. Its own branch and pull
# request. Compile with `gh aw compile dependencies-github-agentic-workflow`
# (design/development.md, "Dependencies").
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
    # git submodule update: the agent fetches tools/hardening after its merge of main.
    - github.com
    # Gradle, its plugins and Maven Central: the ktlint rule set of Hardening.
    - java
    # The Gradle distribution: services.gradle.org redirects to a GitHub release.
    - release-assets.githubusercontent.com
on:
  # Each Monday, and by hand. gh aw chooses a fixed time of the day for this repository.
  schedule: weekly on monday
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
sandbox:
  agent:
    # Gradle builds the ktlint rule set of Hardening there: the sandbox gives a read-only home.
    # The home of a GitHub-hosted runner.
    mounts:
      - /home/runner/.gradle:/home/runner/.gradle:rw
steps:
  # A bind mount needs its folder: Docker creates a missing one for root only.
  - name: Gradle home
    run: mkdir --parents /home/runner/.gradle
  - name: System packages
    run: |
      sudo apt-get --quiet=2 update
      sudo apt-get --quiet=2 install --yes libsqlite3-dev
  # The plugin of the coding rules (tools/hardening), for `mise run check`.
  - name: Hardening
    run: git submodule update --depth=1 --init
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
    - "git submodule update --depth=1 --init"
    - "mise run audit"
    - "mise run check"
  edit:
---

# Update the Dart and Flutter packages

## Branch

Your branch is `deps/github-agentic-workflow`.

1. Look for an open pull request of this repository whose head branch is
   `deps/github-agentic-workflow`.
   - If there is one, run `git checkout deps/github-agentic-workflow`, then
     `git merge origin/main`. You add your commits to this pull request.
   - If there is none, run `git checkout -B deps/github-agentic-workflow origin/main`.
2. Run `git submodule update --depth=1 --init`: the branch can pin another commit of
   Hardening (`tools/hardening`), the plugin of `mise run check`. Never change
   `tools/hardening` yourself: only the merge of main moves it.

<!-- The steps: gh aw puts them before this text. -->
{{#runtime-import .github/prompts/dependencies.md}}

## Result

If you made commits, give the text of step 4:

- If the pull request of the section "Branch" is open, push your commits to it, and add the text
  to the end of its body.
- Else, create a pull request from the branch `deps/github-agentic-workflow`, with the text as
  its body.
