## 1.0.1

- Formatted `lib/src/widgets/async_search_controller.dart` with `dart format .` to satisfy pub.dev static analysis checks.

## 1.0.0

- Initial production release of `dart_flow_control`.
- Added pure-Dart flow-control primitives:
  - `Debouncer` with leading/trailing edges, `maxWait`, `flush()`, `cancel()`, and `isPending`.
  - `Throttler` with leading/trailing execution, `remainingCooldown`, `isCoolingDown`, and `reset()`.
  - `RateLimiter` supporting `RateLimitStrategy.slidingWindow` and `RateLimitStrategy.tokenBucket` with `remainingQuota` and `retryAfter`.
  - `AsyncLatestRunner` preventing out-of-order async race conditions by discarding stale in-flight futures.
- Added lifecycle-aware Flutter widgets:
  - `DebouncedBuilder<T>` for auto-disposing reactive debounced values.
  - `ThrottledTap` for double-tap protection with live cooldown state.
  - `AsyncSearchController<T>` & `AsyncSearchState<T>` combining `Debouncer`, `AsyncLatestRunner`, and `ValueNotifier`.
