# Versions and releases

`mise run local:deploy-apk` builds for 64-bit ARM phones only (almost all
phones today): the APK is 24 MB instead of 66 MB. It sets the version from
git. When one phone is ready, it installs the APK as an update. It does not
install an older build over a newer one. A phone is ready when it is the
only one connected and it allows USB debugging.

The version comes from git tags, written in no file:

- A commit tagged `v1.2.3` is version `1.2.3`. A later commit is
  `1.2.3-4-gabc1234` (4 commits after, then its hash), with `-dirty` when
  tracked files have changes. Before the first tag: `0.0.0`.
- The build number (Android's `versionCode`, at most 2 100 000 000) is
  made from the version: `MAJOR·10⁷ + MINOR·10⁵ + PATCH·10³ + commits since
  the tag`. `1.2.3` is `10203000`, 4 commits later `10203004`. It grows with
  every version and every commit, so the phone accepts each build as an
  update. Limits: minor and patch up to 99, up to 999 commits between two
  tags.
- The version shows at the bottom of the settings and in the User-Agent
  (`Podkast/1.2.3`).

To publish a release:

```bash
git tag v1.2.3
```

```bash
git push origin v1.2.3
```

```bash
mise run local:create-release
```

`mise run local:create-release` builds the APK on this computer, so it is
signed with the same key as the app on the phone, and the phone accepts it
as an update. It does not install the APK: run `mise run local:deploy-apk`
for that. It creates the GitHub release `v1.2.3` with `podkast-1.2.3.apk`
and the list of commits since the previous tag. Use a minor version
(`1.3.0`) for features, a patch version (`1.2.4`) for fixes.
