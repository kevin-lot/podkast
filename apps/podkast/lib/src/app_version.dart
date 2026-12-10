/// The app's version: see [appVersion].
library;

/// From the last git tag `podkast-v<version>`, set by the `local:` build tasks
/// (`--dart-define=APP_VERSION`); `dev` for other builds and tests.
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
