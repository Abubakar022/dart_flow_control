/// Zero-dependency Dart & Flutter concurrency and UI flow-control toolkit.
///
/// Provides pure-Dart controllers ([Debouncer], [Throttler], [RateLimiter],
/// [AsyncLatestRunner]) and lifecycle-aware Flutter widgets
/// ([DebouncedBuilder], [ThrottledTap], [AsyncSearchController]) to eliminate
/// duplicate API calls, double-taps, out-of-order async race conditions, and
/// `setState() called after dispose()` errors.
library dart_flow_control;

export 'src/core/async_latest_runner.dart';
export 'src/core/debouncer.dart';
export 'src/core/rate_limiter.dart';
export 'src/core/throttler.dart';
export 'src/widgets/async_search_controller.dart';
export 'src/widgets/debounced_builder.dart';
export 'src/widgets/throttled_tap.dart';
