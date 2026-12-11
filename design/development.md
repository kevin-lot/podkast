# Development

The repository is a pub workspace (`pubspec.yaml` at the root): each app of
`apps/` and each package of `packages/` is a member. Run the pub commands at
the root:

```bash
flutter pub get
```

Regenerate the drift and Riverpod code of all the apps after a change of a
database or a provider (or `dart run build_runner build -d` in the folder
of one app):

```bash
dart run build_runner build -d --workspace
```

## Shared packages

A package of `packages/` keeps the code that two apps use
([decision 0001](decision/0001-monorepo.md)). An app adds it as a path
dependency.

- `shared_ui`: the widgets of the two apps. `SpinningRefresh` (pull to
  refresh with the logo of the app, that turns) and the system setting
  that removes the animations (`motion.dart`).

GitHub Actions checks the workflows (actionlint), the shell scripts
(shellcheck, shfmt), the generated code of each app (`build_runner` must
change nothing) and the format, then runs `mise run hardening:check`
(`dart analyze` on all the apps and the repository rules) and the
tests of each app and package on every push (`.github/workflows/ci.yml`). Locally, the
same checks, at the root:

```bash
mise run check
```

After the tests of an app, the check runs its
`test/support/failing_app.dart` alone, when the app has one. This test fails
on purpose: the run must end, and not hang until the timeout.

The analysis options of the root apply to each app. The analyzer also checks the coding rules with the plugin of
Hardening (`tools/hardening`, a git submodule): for example the named
arguments in alphabetical order, and comments of 1 or 2 lines.

`mise run hardening:check` also checks the repository rules of Hardening
(the lock of the tools, the Gradle checksum, the workflows). To apply its
automatic fixes, to all the files or to some files:

```bash
mise run hardening:fix
```

```bash
mise run hardening:fix -- apps/podkast/lib/main.dart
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
all is up to date. Its pull requests do not start the CI: start the CI by
hand on the pull request, then read it like any other. Flutter itself is
not updated: change it in `mise.toml`.

The agent job cannot push: the code of the new package versions
(`build_runner`, the tests) runs without write access. A separate job pushes
the branch and opens the pull request.

It runs each Monday. To start it by hand: *Actions → Update the
Dart and Flutter packages → Run workflow*. After a change to the `.md` file,
compile it with the `gh aw` extension, and commit the two files:

```bash
gh extension install github/gh-aw
```

```bash
gh aw compile dependencies-github-agentic-workflow
```

Do not edit `dependencies-github-agentic-workflow.lock.yml`: `gh aw compile`
writes it.

The steps of the agent are in `.github/prompts/dependencies.md`. The workflow
reads this file when it runs: a change to the steps needs no compile. The
workflow adds its sections "Branch" (the branch of the pull request) and
"Result" (the pull request).

The same agent runs locally, on the current branch:

```bash
mise run local:dependencies
```

Run it in a worktree, on a new branch, with no local changes: the task
refuses main, a detached HEAD and a changed working tree. There is no sandbox: the agent
works with your rights, but runs only the commands of the task. It commits
and does not push. Extra arguments go to `claude`, for example
`mise run local:dependencies --model opus`. The model, the effort and the
commands are the same as in the workflow: change them in the two files.

The `audit` job of the CI looks for the known advisories of the packages
in `pubspec.lock` on every push: a new advisory makes the CI red. The
dependency agent runs it too, when it runs, and updates the packages that
have a fixed version. Locally:

```bash
mise run audit
```

When an advisory has no fix, or does not touch the apps, accept it in
`osv-scanner.toml`, with the reason:

```toml
[[IgnoredVulns]]
id = "GHSA-xxxx-xxxx-xxxx"
reason = "<package>, no fixed version. <Why it does not touch the apps.>"
```
