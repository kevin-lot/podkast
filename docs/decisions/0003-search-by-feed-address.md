# 0003. Search for a show by the address of its feed

- Date: 2026-12-07
- Status: rejected
- Pull request: [#14](https://github.com/kevin-lot/podkast/pull/14)

## Context

The search asks two directories: Podcast Index and Apple. Some shows are in
neither directory. "Relire Tintin" is an example.

The proposal: the user pastes the address of a feed or of a web page. The
app reads the show from that address.

## Decision

We reject the proposal. The search asks only the directories.

### Reason

When no directory lists a feed, the show is most often dead. Its mp3 files
are no longer on the server. So the search by address finds a show that
cannot play.

### Second reason

The feature is complex for few shows. The reviews of pull request #14 found
many difficult cases:

- A web page can announce many feeds. The first feed is often not the
  podcast.
- A redirect can be temporary. The final URL can expire.
- Unicode domains need punycode.
- The cache must not keep the failures that can pass.

## Other options

| Option | Why we did not choose it |
| --- | --- |
| Read a feed address and a web page | A page often announces a feed that is not the podcast. |
| Read only a feed address | The mp3 files of these shows are most often gone. |

## Consequences

- A show that no directory lists cannot be found in the app.
- The search code stays simple.
- Main does not keep the code of the feature: the repository merges with
  a squash. The pull request #14 on GitHub keeps its commits. Commit
  484a4d6 has the last full version.
- Propose the feature again only if many shows with working mp3 files are
  missing from the directories.
