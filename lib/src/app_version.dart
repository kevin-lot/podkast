/// The app's version: see [appVersion].
library;

/// From the last git tag `v<version>`, set by `mise run local:deploy-apk`
/// (`--dart-define=APP_VERSION`); `dev` for other builds and tests.
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
