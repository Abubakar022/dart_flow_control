import 'dart:collection';

/// The rate-limiting algorithm used by [RateLimiter].
enum RateLimitStrategy {
  /// Refills tokens continuously up to `maxCalls` over `duration`.
  tokenBucket,

  /// Tracks exact call timestamps within a rolling `duration` window.
  slidingWindow,
}

/// The immutable outcome of a [RateLimiter.tryAcquire] or [RateLimiter.run]
/// call.
class RateLimitResult {
  /// Creates an immutable [RateLimitResult].
  const RateLimitResult({
    required this.allowed,
    required this.remainingQuota,
    required this.retryAfter,
  });

  /// Whether the call was permitted under the rate limit.
  final bool allowed;

  /// Number of calls still available in the current window or bucket.
  final int remainingQuota;

  /// How long to wait before the next call will be allowed, or
  /// [Duration.zero] if [allowed] is `true`.
  final Duration retryAfter;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RateLimitResult &&
        other.allowed == allowed &&
        other.remainingQuota == remainingQuota &&
        other.retryAfter == retryAfter;
  }

  @override
  int get hashCode => Object.hash(allowed, remainingQuota, retryAfter);

  @override
  String toString() {
    return 'RateLimitResult(allowed: $allowed, '
        'remainingQuota: $remainingQuota, retryAfter: $retryAfter)';
  }
}

/// A rate limiter capping execution to at most [maxCalls] per [duration].
///
/// Supports both [RateLimitStrategy.slidingWindow] (exact rolling window) and
/// [RateLimitStrategy.tokenBucket] (smooth continuous refill).
///
/// ```dart
/// final limiter = RateLimiter(
///   maxCalls: 5,
///   duration: const Duration(seconds: 10),
///   strategy: RateLimitStrategy.tokenBucket,
/// );
///
/// final result = limiter.run(() => sendAnalyticsEvent());
/// if (!result.allowed) {
///   print('Rate limited. Retry after ${result.retryAfter}');
/// }
/// ```
class RateLimiter {
  /// Creates a [RateLimiter] allowing up to [maxCalls] per [duration].
  ///
  /// An optional [clock] function may be provided for deterministic time
  /// calculations in tests; it defaults to [DateTime.now].
  ///
  /// Throws an [ArgumentError] if [maxCalls] is not positive or [duration] is
  /// not positive.
  RateLimiter({
    required this.maxCalls,
    required this.duration,
    this.strategy = RateLimitStrategy.slidingWindow,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    if (maxCalls <= 0) {
      throw ArgumentError.value(maxCalls, 'maxCalls', 'Must be positive.');
    }
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration', 'Must be positive.');
    }
    _tokens = maxCalls.toDouble();
    _lastRefill = _clock();
  }

  /// Maximum number of calls permitted within [duration].
  final int maxCalls;

  /// The time window or refill period for [maxCalls].
  final Duration duration;

  /// The rate-limiting algorithm used to enforce limits.
  final RateLimitStrategy strategy;

  final DateTime Function() _clock;
  final Queue<DateTime> _timestamps = Queue<DateTime>();
  late double _tokens;
  late DateTime _lastRefill;
  bool _isDisposed = false;

  /// Whether this controller has been disposed.
  bool get isDisposed => _isDisposed;

  /// The number of calls currently available without waiting.
  int get remainingQuota {
    if (_isDisposed) return 0;
    final now = _clock();
    if (strategy == RateLimitStrategy.slidingWindow) {
      _pruneWindow(now);
      return (maxCalls - _timestamps.length).clamp(0, maxCalls);
    }
    _refillTokens(now);
    return _tokens.floor().clamp(0, maxCalls);
  }

  /// The duration to wait before a call will be allowed, or [Duration.zero]
  /// if quota is currently available.
  Duration get retryAfter {
    if (_isDisposed) return Duration.zero;
    final now = _clock();
    if (strategy == RateLimitStrategy.slidingWindow) {
      _pruneWindow(now);
      if (_timestamps.length < maxCalls) {
        return Duration.zero;
      }
      final wait = duration - now.difference(_timestamps.first);
      return wait.isNegative ? Duration.zero : wait;
    }
    _refillTokens(now);
    return _computeTokenRetryAfter();
  }

  /// Attempts to acquire one unit of quota without executing a callback.
  ///
  /// Returns a [RateLimitResult] with [RateLimitResult.allowed] indicating
  /// whether quota was granted. Calling after [dispose] returns a disallowed
  /// result.
  RateLimitResult tryAcquire() {
    if (_isDisposed) {
      return const RateLimitResult(
        allowed: false,
        remainingQuota: 0,
        retryAfter: Duration.zero,
      );
    }

    final now = _clock();
    if (strategy == RateLimitStrategy.slidingWindow) {
      _pruneWindow(now);
      if (_timestamps.length < maxCalls) {
        _timestamps.addLast(now);
        return RateLimitResult(
          allowed: true,
          remainingQuota: (maxCalls - _timestamps.length).clamp(0, maxCalls),
          retryAfter: Duration.zero,
        );
      }
      final wait = duration - now.difference(_timestamps.first);
      return RateLimitResult(
        allowed: false,
        remainingQuota: 0,
        retryAfter: wait.isNegative ? Duration.zero : wait,
      );
    }

    _refillTokens(now);
    if (_tokens >= 1.0) {
      _tokens -= 1.0;
      return RateLimitResult(
        allowed: true,
        remainingQuota: _tokens.floor().clamp(0, maxCalls),
        retryAfter: Duration.zero,
      );
    }

    return RateLimitResult(
      allowed: false,
      remainingQuota: 0,
      retryAfter: _computeTokenRetryAfter(),
    );
  }

  /// Attempts to acquire quota and, if allowed, executes [action].
  ///
  /// Returns the [RateLimitResult] describing whether [action] ran, the
  /// remaining quota, and any retry delay.
  RateLimitResult run(void Function() action) {
    final result = tryAcquire();
    if (result.allowed) {
      action();
    }
    return result;
  }

  /// Restores full quota and clears all recorded timestamps.
  void reset() {
    if (_isDisposed) return;
    _timestamps.clear();
    _tokens = maxCalls.toDouble();
    _lastRefill = _clock();
  }

  /// Marks this rate limiter as disposed and clears internal state.
  ///
  /// Subsequent calls to [tryAcquire], [run], [reset], or [dispose] are safe
  /// no-ops.
  void dispose() {
    if (_isDisposed) return;
    _timestamps.clear();
    _tokens = 0;
    _isDisposed = true;
  }

  void _pruneWindow(DateTime now) {
    while (_timestamps.isNotEmpty &&
        now.difference(_timestamps.first) >= duration) {
      _timestamps.removeFirst();
    }
  }

  void _refillTokens(DateTime now) {
    final elapsedUs = now.difference(_lastRefill).inMicroseconds;
    if (elapsedUs <= 0) return;
    final added = elapsedUs * (maxCalls / duration.inMicroseconds);
    _tokens = (_tokens + added).clamp(0.0, maxCalls.toDouble());
    _lastRefill = now;
  }

  Duration _computeTokenRetryAfter() {
    if (_tokens >= 1.0) return Duration.zero;
    final deficit = 1.0 - _tokens;
    final microseconds = (deficit * duration.inMicroseconds / maxCalls).ceil();
    return Duration(microseconds: microseconds < 0 ? 0 : microseconds);
  }
}
