# dart_flow_control

Zero-dependency Dart & Flutter concurrency and UI flow-control toolkit. Eliminates duplicate API calls, accidental double-taps, out-of-order async race conditions, and `setState() called after dispose()` errors across all 6 Flutter platforms.

## Features

- **Zero third-party dependencies** — pure Dart & Flutter SDK only.
- **Zero memory leaks** — every controller implements `dispose()` to cancel all `Timer` instances, resolve pending `Completer`s safely, and turn post-dispose calls into safe no-ops.
- **Deterministic testability** — compatible with `fake_async` / `flutter_test` time-travel and injectable `clock` functions.
- **Lifecycle-aware Flutter widgets** — `DebouncedBuilder`, `ThrottledTap`, and `AsyncSearchController`.

## Comparison

| Primitive | Primary Use Case | Execution Timing | Key Capabilities |
| --- | --- | --- | --- |
| `Debouncer` | Search inputs, resize events | After quiet `duration` (or `maxWait`) | `leading`, `trailing`, `maxWait`, `flush()`, `cancel()` |
| `Throttler` | Payment & submit buttons | Once per cooldown `duration` | `leading`, `trailing`, `isCoolingDown`, `remainingCooldown`, `reset()` |
| `RateLimiter` | API quotas, analytics bursts | Up to `maxCalls` per `duration` | `slidingWindow`, `tokenBucket`, `remainingQuota`, `retryAfter` |
| `AsyncLatestRunner` | Out-of-order async requests | Immediately, latest-only resolves | Discards stale futures & stale errors automatically |

## Installation

```yaml
dependencies:
  dart_flow_control: ^1.0.0
```

## Quick Start

### 1. Race-Condition-Free Live Search (`AsyncSearchController`)

```dart
final searchController = AsyncSearchController<List<String>>(
  debounceDuration: const Duration(milliseconds: 300),
  onSearch: (query) => api.searchUsers(query),
);

// Bind to input:
// onChanged: searchController.search

// Listen in UI:
ValueListenableBuilder<AsyncSearchState<List<String>>>(
  valueListenable: searchController,
  builder: (context, state, _) {
    if (state.isLoading) return const Text('Searching...');
    if (state.hasError) return Text('Error: ${state.error}');
    final items = state.data ?? const <String>[];
    return Text('Results: ${items.join(', ')}');
  },
);
```

### 2. Double-Tap-Proof Payment Button (`ThrottledTap`)

```dart
ThrottledTap(
  duration: const Duration(seconds: 2),
  onTap: () => submitPayment(),
  builder: (context, trigger, isCoolingDown, remaining) {
    return GestureDetector(
      onTap: isCoolingDown ? null : trigger,
      child: Text(
        isCoolingDown
            ? 'Wait ${remaining.inMilliseconds}ms'
            : 'Pay Now',
      ),
    );
  },
)
```

### 3. Rate Limiting (`RateLimiter`)

```dart
final limiter = RateLimiter(
  maxCalls: 5,
  duration: const Duration(seconds: 10),
  strategy: RateLimitStrategy.tokenBucket,
);

final result = limiter.run(() => sendAnalyticsEvent());
if (!result.allowed) {
  print('Rate limited. Retry after ${result.retryAfter}');
}
```

### 4. Reactive Debounced Values (`DebouncedBuilder`)

```dart
DebouncedBuilder<String>(
  value: rawQuery,
  duration: const Duration(milliseconds: 300),
  maxWait: const Duration(seconds: 2),
  builder: (context, debouncedQuery) {
    return Text('Committed: $debouncedQuery');
  },
)
```

### 5. Latest-Only Async Tasks (`AsyncLatestRunner`)

```dart
final runner = AsyncLatestRunner<String>();

// If Request A takes 2s and Request B (fired 300ms later) takes 200ms,
// Request A resolves with null and its late response is discarded.
final result = await runner.run(() => fetchLatestData());
if (result != null) {
  updateUi(result);
}
```

## Example

See [example/lib/main.dart](example/lib/main.dart) for a complete interactive showcase.
