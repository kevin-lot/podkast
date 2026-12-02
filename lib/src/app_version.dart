/// The app's version: see [appVersion].
library;

/// From the last git tag `v<version>`, passed at build time by `mise run apk`
/// (`--dart-define=APP_VERSION`); `dev` for other builds and tests.
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
