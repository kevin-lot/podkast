/// The version of the app: see [appVersion].
library;

/// From the last git tag of the app, set by the `local:` build tasks
/// (`--dart-define=APP_VERSION`); `dev` for other builds and tests.
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
