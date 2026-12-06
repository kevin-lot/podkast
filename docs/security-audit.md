# Security audit

Started on 2026-12-03. One section for each part of the plan. Severity:
critical, high, medium, low, info.

## Part 2: data from the network

The attacker controls a feed, or a server that a feed points to. Podkast
reads feeds from any server.

### Checked and safe

- **XML external entities (XXE)**: the `xml` package does not read
  external entities. `<!ENTITY x SYSTEM "file:///etc/hostname">` gives the
  text `&x;`.
- **Entity expansion ("billion laughs")**: internal entities are not
  expanded. 10 levels of 10 entities give 4 characters, in 0 ms.
- **Deep nesting**: 200 000 nested elements parse in 0.4 s, with no stack
  overflow.
- **File names from feed data**: `safeFileName` removes `/`, `\` and the
  other separators, and the trailing dots: `..` becomes `Untitled`. The
  downloads and the next-episode files use a SHA-1 name. The audio
  extension comes from a fixed list.
- **OPML import**: only `http` and `https` feed URLs are kept.
- **Apple rating page**: a fixed `https` host, and a regular expression
  with a number in it.
- **Episode and podcast descriptions**: shown as plain text, never as HTML.
- **Episode and podcast links**: stored, never opened.
- **Tag and MP3 duration readers**: 400 broken MP3 files (random bytes,
  cut files): no crash. See finding 5 for the speed.

### Findings

#### 1. No HTTP timeout (medium, fixed)

- **Where**: all the HTTP requests: feeds (`RssFeedClient`), search,
  Apple ratings, downloads, the next-episode fetch, "Save to computer".
- **Scenario**: a server accepts the connection, then sends nothing. The
  request waits for ever:
  - a feed refresh keeps one of its slots: the other subscriptions in its
    queue are not refreshed;
  - a download stays "running", with its foreground service, until
    Android stops it (6 hours a day).
- **Fix**: `newHttpClient()` (`lib/src/data/http_client.dart`), the
  default client of every service: a server silent for 30 s (to connect,
  to answer, or in the body) stops the request with a `TimeoutException`.
  "Save to computer" then tries again, as for a dropped connection.

#### 2. No size limit (medium, fixed)

- **Where**:
  - feeds: `response.bodyBytes` keeps the whole body in memory;
  - downloads: the free-space check uses `Content-Length`, then the body
    is written with no limit;
  - the next-episode fetch: no limit.
- **Scenario**: a feed of several GB, or with no end, stops the app (out
  of memory). An audio server that sends more than its `Content-Length`,
  or no `Content-Length`, fills the storage of the phone.
- **Fix**: `limitedTo` and `bytesUpTo` (`http_client.dart`) stop a body
  past its `Content-Length` (a server that sends more than it said), or
  past a maximum: 50 MB for a feed, 1 MB for a chapters file, 2 GB for
  an audio file (downloads, next episode, "Save to computer"). The download then fails, with no
  file left. Limit: a server with no `Content-Length` can still send up
  to 2 GB.

#### 3. A bad duration stops the refresh of other feeds (medium, fixed)

- **Where**: `parseItunesDuration` (`rss_feed.dart`), and
  `FeedRepository._refreshEach`, which catches only `Exception`.
- **Scenario**: `<itunes:duration>NaN</itunes:duration>` or `Infinity`
  throws `UnsupportedError` (an `Error`, not an `Exception`):
  - the feed is not read;
  - the error leaves the refresh worker: the other subscriptions in its
    queue are not refreshed.

  A very large number (`99999999999999999999`) gives a negative duration.
  This can come from a broken feed, not only from an attacker.
- **Fix**: `parseItunesDuration` keeps only finite durations up to 1 000
  hours, else null. Tested with `NaN`, `Infinity` and huge numbers.

#### 4. A feed can give any URL scheme (low, fixed)

- **Where**: `_uri` in `rss_feed.dart` keeps any URL with a scheme, for
  the audio, the artwork and the links.
- **Scenario**: a remote feed gives `file:///…`, `data:`, `ytdl://` or
  `javascript:`:
  - the player opens a local file. On Linux, mpv accepts `file`, `data`,
    `tcp`, `udp`, `rtp` (media_kit's list) and maybe its `ytdl` hook if
    yt-dlp is installed (not checked);
  - the artwork shows any local image of the computer or phone. Only the
    user sees it: nothing is sent.

  The links are never opened: `javascript:` has no effect.
- **Fix**: `_uri` keeps only `http` and `https` URLs, as the OPML import
  does: an episode with another audio URL is skipped, another artwork is
  dropped. Local podcasts make their own `file:` URLs and do not use
  `_uri`.

#### 5. Slow reading of broken ID3 tags (low)

- **Where**: `audio_metadata_reader` 1.8.1, called by the scan of the
  podcasts folder.
- **Scenario**: some broken files of 200 to 4 000 bytes take 0.5 s to
  7 s to read (`readMetadata` then throws). Such files can come from a
  feed, with "Save to computer". The scan runs in its own isolate: the UI
  does not stop, but a folder with many such files scans slowly.
- **Fix**: none in Podkast for now. To report to the package, with a
  sample file.

#### 6. Redirects and local addresses (info)

- The `http` package follows up to 5 redirects, also from `https` to
  `http`. A feed can point to an address of the local network
  (`192.168.x.x`): Podkast then sends a GET request there, and its answer
  is not sent to the attacker.
- See part 3 (network), with `usesCleartextTraffic`.

### Not covered

- The JSON of Podcast Index and of the iTunes Search API: fixed `https`
  hosts.
- Image decoding: `Artwork` decodes at the display size.

## Part 7: GitHub Actions

Compared with lokal-drive. Lokal-drive did these things:
- it lists the git commands of its agent one by one;
- rulesets protect `main` and the `v*` tags;
- `cargo audit` checks the dependency advisories;
- the actions are pinned by SHA.

Podkast has the pinned actions (f32f6e9) and actionlint (b845952).

### Facts

- The repository is private, on GitHub Free. The rulesets and branch
  protection API answers 403 ("Upgrade to GitHub Pro"): nothing protects
  `main` or the `v*` tags. Lokal-drive is public: on GitHub Free, a
  public repository has rulesets, a private one does not.
- Default `GITHUB_TOKEN` permissions: `read`. Actions cannot approve pull
  requests.
- No environment, one repository secret (`ANTHROPIC_API_KEY`, not set yet:
  the weekly agent does not run for now).
- The agent job (`dependencies-claude-code-action.yml`):
  - has `contents: write`, `pull-requests: write` and `id-token: write`;
    claude-code-action also gets a token of the Claude GitHub App;
  - its checkout keeps the token in `.git/config` (`persist-credentials`
    is true by default);
  - runs `flutter pub upgrade`, then `dart run build_runner` (the builders
    are code of the dependencies) and `mise run check` (the tests run the
    code of the packages), in the step where Claude runs;
  - that step has `ANTHROPIC_API_KEY` in its environment (action.yml of
    claude-code-action at the pinned SHA, line 352);
  - Claude reads text from outside: the CHANGELOGs of the new versions;
  - its tools include `Bash(git *)` and `Edit`.

### Findings

#### 7.1 The weekly agent runs code of the dependencies with a write token, and nothing protects `main` (high, not proven by a test, fixed with A)

- **Scenario**: a new version of a package is malicious (a hijacked
  package, or a dependency of a dependency). `flutter pub upgrade` takes
  it, and `build_runner` or the tests run its code in the agent job. That
  code can:
  - read the token in `.git/config`, push to `main`, or push a tag
    `v1.x.y`. The user then builds the APK from it
    (`mise run local:deploy-apk`, `mise run local:create-release`), and
    installs it on the phone;
  - read `ANTHROPIC_API_KEY` in the environment and send it out (not
    confirmed: it depends on what reaches the child processes).

  A CHANGELOG with instructions for Claude (prompt injection) can get the
  same result with the tools of the agent.
- **Proof**: the facts above. A CI path: no test can show it without
  running a malicious package.
- **Fixes, to choose**:
  - A. Use only the GAW workflow for the weekly update. In GAW, the agent
    job is read only (`contents: read`), its network is limited, and a
    separate job without third-party code pushes the branch and opens the
    pull request, with protected files. Remove the schedule of the
    claude-code-action workflow, or the workflow.
  - B. Split the claude-code-action workflow the same way: one job
    without write permission does the update and gives a patch, a second
    job applies it and pushes. More work, and close to what GAW does.
  - C. Rulesets on `main` (pull request only) and on `v*`, as on
    lokal-drive. A private repository needs GitHub Pro (paid) for them.
    Making Podkast public is not an option: its releases hold the APK,
    which holds the Podcast Index key. The token could then only reach
    the `deps/` branches.
  - D. In all cases: `persist-credentials: false` on the checkout of the
    agent, if the action pushes with its own token (to check).

#### 7.2 The agent may run any git command (medium, fixed)

- `Bash(git *)` allows `git -c core.sshCommand=…` or an alias with `!`:
  any program. Lokal-drive lists only the git commands of its prompt
  (commit cf5392a).
- Smaller than 7.1: `Edit` and `mise run check` can run code too. The fix
  limits what a prompt injection can do with Claude's own tools.
- **Fix**: list the git commands of the prompt, as on lokal-drive.

#### 7.3 No check of the dependency advisories (low, fixed)

- Nothing reads the known advisories of the packages in `pubspec.lock`.
  Lokal-drive runs `cargo audit` on each change and in its agents.
- **Fix**: `osv-scanner` (pinned in `mise.toml`) on `pubspec.lock`, in a
  workflow of its own and in the agents.

#### 7.4 The CI relies on the default token permissions (low, fixed)

- `ci.yml` has no `permissions` key: it is read only because of the
  repository setting. If the setting changes, the CI gets a write token.
- **Fix**: `permissions: contents: read` in `ci.yml`.

#### 7.5 Shared caches (info, checked: not a risk)

- The scheduled runs run on `main`: the caches that they save can be read
  by the CI of `main`.
- The only cache that the agent jobs save is the one of mise-action. At
  the pinned SHA, `cache_save` is true and `cache_save_post` is false: on
  a cache miss, it saves right after the install of the tools, before the
  agent and the code of the packages run. That code cannot get into the
  cache. GAW makes no other cache.
- Side effect, not about security: when an agent job saves the key first,
  the CI gets a cache without the built Flutter tool (about 40 s more).

### Fixes

- 7.4 (9e26f25): `permissions: contents: read` in `ci.yml`.
- 7.1, fix A (3b7bf81): the weekly update is the GAW workflow. Its agent
  job is read only, and the API key stays out of the agent container (the
  `api-proxy` container of gh-aw). The Claude Code Action workflow runs
  only when the user starts it, and its job still runs the code of the
  new packages with a write token.
- 7.2 (5497943): the Claude Code Action agent has only the git commands
  of its prompt.
- 7.3 (d7b4f26): `mise run audit` (osv-scanner 2.7.1 on `pubspec.lock`),
  in `.github/workflows/audit.yml` on each change, and in both agents.
  The GAW agent may reach `api.osv.dev`. No advisory today (176
  packages).

- 7.1, end (2026-12-05): the Claude Code Action workflow is removed, as
  on lokal-drive. No job runs the code of the new packages with a write
  token now. Fix D is not needed.
- zizmor (2026-12-05): see below.
- 7.3, later (2026-12-05): the audit is a job of the CI, not a workflow
  of its own, as on lokal-drive. The job `ci-passed` waits for all the
  jobs: a new advisory makes the CI red.

### Left

- The pull requests of the GAW workflow are made with the default GitHub
  token: they do not start the CI. Start it by hand, or give gh-aw a
  token in the secret `GH_AW_CI_TRIGGER_TOKEN` (the user's choice: a new
  token with write access; not before 2026-12-08).

### Checked and safe

- All the actions are pinned by commit SHA.
- No `pull_request_target`, no `workflow_run`, no event data (`${{ }}`)
  in a `run:` script.
- `pull_request` on a private repository: only the owner can push or
  open pull requests.
- The secret is used only in the step of the agent.
- The release and its signing key stay on the computer of the user
  (`mise run local:create-release`), not in the CI.
- The GAW agent: `contents: read`, a network allowlist, safe outputs with
  `protected-files`.

### zizmor

zizmor 1.33.1 (a linter for the security of workflows) is in `mise.toml`
and in `mise run check`, so the CI runs it too (`--offline`: without the
GitHub API). Its first run found:

- the checkout of `ci.yml` kept its token in `.git` (`artipacked`,
  medium): fixed with `persist-credentials: false`, as nothing there
  pushes;
- the same on the Claude Code Action workflow: gone with the workflow;
- the `npm install` of Claude Code in the file that gh aw generates
  (`adhoc-packages`, low): ignored in `.github/zizmor.yml`. gh aw writes
  this file, and the version is pinned.
