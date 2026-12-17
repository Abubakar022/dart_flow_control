import 'dart:async';

/// A flow-control utility that limits how frequently an action can execute,
/// enforcing a cooldown period of [duration] between executions.
///
/// By default, [leading] is `true` and [trailing] is `false`, making it ideal
/// for preventing accidental double-taps on payment or submit buttons.
///
/// ```dart
/// final throttler = Throttler(duration: const Duration(milliseconds: 500));
///
/// throttler.run(() => submitOrder());
/// // Subsequent taps within 500ms are ignored.
/// ```
class Throttler {
  /// Creates a [Throttler] with the given cooldown [duration].
  ///
  /// An optional [clock] function may be provided for deterministic time
  /// calculations in tests; it defaults to [DateTime.now].
  ///
  /// Throws an [ArgumentError] if [duration] is negative.
  Throttler({
    required this.duration,
    this.leading = true,
    this.trailing = false,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    if (duration.isNegative) {
      throw ArgumentError.value(duration, 'duration', 'Must be non-negative.');
    }
  }

  /// The minimum cooldown interval between executions.
  final Duration duration;

  /// Whether to execute immediately on the leading edge when not cooling down.
  final bool leading;

  /// Whether to execute the latest queued call when the cooldown completes.
  final bool trailing;

  final DateTime Function() _clock;

  Timer? _cooldownTimer;
  DateTime? _cooldownStartedAt;
  void Function()? _pendingAction;
  bool _isCoolingDown = false;
  bool _isDisposed = false;

  /// Whether the throttler is currently in its cooldown period.
  bool get isCoolingDown => _isCoolingDown;

  /// Whether this controller has been disposed.
  bool get isDisposed => _isDisposed;

  /// The remaining time in the current cooldown period, or [Duration.zero]
  /// when not cooling down.
  Duration get remainingCooldown {
    if (_isDisposed || !_isCoolingDown || _cooldownStartedAt == null) {
      return Duration.zero;
    }
    final elapsed = _clock().difference(_cooldownStartedAt!);
    final remaining = duration - elapsed;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Attempts to execute [action] according to the throttle configuration.
  ///
  /// Calling [run] after [dispose] is a safe no-op.
  void run(void Function() action) {
    if (_isDisposed) return;

    if (!_isCoolingDown) {
      _startCooldown();
      if (leading) {
        action();
      } else if (trailing) {
        _pendingAction = action;
      }
      return;
    }

    if (trailing) {
      _pendingAction = action;
    }
  }

  /// Clears the active cooldown and discards any pending trailing action.
  void reset() {
    if (_isDisposed) return;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _cooldownStartedAt = null;
    _pendingAction = null;
    _isCoolingDown = false;
  }

  /// Cancels active timers and marks this controller as disposed.
  ///
  /// Subsequent calls to [run], [reset], or [dispose] are safe no-ops.
  void dispose() {
    if (_isDisposed) return;
    reset();
    _isDisposed = true;
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    _isCoolingDown = true;
    _cooldownStartedAt = _clock();
    _cooldownTimer = Timer(duration, _onCooldownComplete);
  }

  void _onCooldownComplete() {
    if (_isDisposed) return;
    _cooldownTimer = null;

    final action = _pendingAction;
    _pendingAction = null;

    if (action != null && trailing) {
      _startCooldown();
      action();
    } else {
      _isCoolingDown = false;
      _cooldownStartedAt = null;
    }
  }
}
