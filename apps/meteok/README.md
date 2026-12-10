# Meteok

A weather app made with Flutter, for **Android 15** or later. It is a
personal app: built for my own devices only, not published in a store.

For now, it shows only an empty screen.

All the docs: [doc/DOC.md](../../doc/DOC.md) of the root.

## Install

First set up the repository: the README of the root (tools and packages).
Then, from the root:

```bash
cd apps/meteok
```

```bash
mise run local:deploy-apk
```

The task installs the APK as an update when one phone is ready. Without one
phone ready, it only builds and tells why.

Do not use `flutter run` on the phone: its build number is 1, so it
uninstalls the app and all its data. The tasks set the build number from
git.
