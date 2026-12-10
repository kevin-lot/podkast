# 0005. Android 15 is the minimum version
- Date: 2026-12-08
- Status: accepted

## Context

[Decision 0004](0004-android-only.md) made Android the only platform. The
app still ran on old Android versions, and it had code for them:

- The storage permissions `READ_EXTERNAL_STORAGE` and
  `WRITE_EXTERNAL_STORAGE`, and `requestLegacyExternalStorage`.
- `device_info_plus`, to choose the audio permission from the Android
  version.
- Version checks in the download service, for Android 8, 10 and 12.
- Resources for Android 7 and earlier: the old launcher icons and a
  second splash background.

The user's phone runs Android 15 or later. Nobody runs the app on an older
version, so this code was never tested.

## Decision

### Minimum version

`minSdk` is 35: Android 15. Android does not install the app on an older
version.

### Code

The code for Android 14 and earlier goes:

- The manifest asks only for the permissions of Android 15.
- The audio permission is always `READ_MEDIA_AUDIO`. `device_info_plus`
  goes.
- The download service has no version checks. It keeps the Android 15
  `onTimeout` of the `dataSync` service.
- The old launcher icons and the `-v21` and `-v26` resource folders go.

The plugins keep their own code for old versions: the app does not change
them.

## Other options

| Option | Why not |
|---|---|
| Keep the minimum of Flutter | The code for old versions has a cost, and no device runs it. |
| Android 16 or later | The phone may not have Android 16. Android 15 already removes all the old permission code. |

## Consequences

- New code does not check the Android version for 15 or earlier.
- A doc does not tell how an older Android version works.
- Before an install, make sure that the phone runs Android 15 or later.
- To raise the minimum again, write a new decision.
