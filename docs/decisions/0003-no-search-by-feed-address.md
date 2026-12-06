# 0003. Do not search for a show by the address of its feed

- Date: 2026-12-07
- Status: accepted
- Pull request: [#14](https://github.com/kevin-lot/podkast/pull/14)

## Context

The search asks two directories: Podcast Index and Apple. Some shows are in
neither directory. "Relire Tintin" is an example.

Pull request #14 added a search by address. The user pastes the address of
a feed or of a web page, and the app reads the show from it.

The review found many difficult cases:

- A web page can announce many feeds. The first feed is often not the
  podcast.
- A redirect can be temporary. The final address can expire.
- Unicode domains need punycode.
- The cache must not keep the failures that can pass.

Most shows that no directory lists are old. Their audio files are often no
longer on the server.

## Decision

The app does not search by address. The search asks only the directories.

## Other options

| Option | Why we did not choose it |
| --- | --- |
| Read a feed address and a web page | A page often announces a feed that is not the podcast. |
| Read only a feed address | The code stays complex for few shows, and their audio is often gone. |

## Consequences

- A show that no directory lists cannot be found in the app.
- The search code stays simple.
- Do the search by address again only if many shows with working audio are
  missing from the directories.
