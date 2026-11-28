/// The app's [ProviderScope] settings, shared by `main` and the tests.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Riverpod 3 retries failed providers on its own, with growing delays.
/// Podkast doesn't: failures show with a "Retry" button or a pull to
/// refresh, and timers left pending would break widget tests.
Duration? noRetry(int retryCount, Object error) => null;
