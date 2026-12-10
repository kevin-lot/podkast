/// The app's [ProviderScope] settings, shared by `main` and the tests.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Riverpod 3 retries failed providers by itself. Podkast does not: failures
/// show a Retry button, and pending timers break widget tests.
Duration? noRetry(int retryCount, Object error) => null;
