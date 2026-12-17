import 'dart:async';

/// A flow-control utility that delays executing an action until a quiet period
/// of [duration] has elapsed since the last invocation.
///
/// Supports optional [leading] edge execution, [trailing] edge execution, and
/// a [maxWait] upper bound to guarantee periodic execution during continuous
/// bursts of calls.
///
/// All timers are automatically cancelled when [dispose] is called, making it
/// safe against memory leaks and post-dispose callbacks.
///
/// ```dart
/// final debouncer = Debouncer(
///   duration: const Duration(milliseconds: 300),
///   maxWait: const Duration(seconds: 2),
/// );
///
/// debouncer.run(() => fetchSuggestions(query));
/// // Later, in dispose():
/// debouncer.dispose();
/// ```
class Debouncer {
  /// Creates a [Debouncer] with the given [duration] and edge options.
  ///
  /// Throws an [ArgumentError] if [duration] or [maxWait] is negative.
  Debouncer({
    required this.duration,
    this.leading = false,
    this.trailing = true,
    this.maxWait,
  }) {
    if (duration.isNegative) {
      throw ArgumentError.value(duration, 'duration', 'Must be non-negative.');
    }
    if (maxWait != null && maxWait!.isNegative) {
      throw ArgumentError.value(maxWait, 'maxWait', 'Must be non-negative.');
    }
  }

  /// The quiet period to wait before executing the trailing action.
  final Duration duration;

  /// Whether to execute the action immediately on the leading edge of a burst.
  final bool leading;

  /// Whether to execute the action on the trailing edge after [duration].
  final bool trailing;

  /// Optional maximum time an action can be delayed before forced execution.
  final Duration? maxWait;

  Timer? _timer;
  Timer? _maxWaitTimer;
  void Function()? _pendingAction;
  bool _isDisposed = false;

  /// Whether a trailing action is currently scheduled to run.
  bool get isPending => _pendingAction != null;

  /// Whether this controller has been disposed.
  bool get isDisposed => _isDisposed;

  /// Schedules [action] according to the configured [leading], [trailing],
  /// and [maxWait] behavior.
  ///
  /// Calling [run] after [dispose] is a safe no-op.
  void run(void Function() action) {
    if (_isDisposed) return;

    final isFirstInBurst = _timer == null;
    _timer?.cancel();
    _timer = Timer(duration, _onTimerComplete);

    if (leading && isFirstInBurst) {
      action();
      if (!trailing) {
        return;
      }
      // When both leading and trailing are true, the first call already ran;
      // only subsequent calls in the burst should schedule a trailing run.
      return;
    }

    if (!trailing) {
      return;
    }

    _pendingAction = action;

    if (maxWait != null && _maxWaitTimer == null) {
      _maxWaitTimer = Timer(maxWait!, _onMaxWaitComplete);
    }
  }

  /// Immediately executes any pending trailing action and cancels active timers.
  ///
  /// Does nothing if no trailing action is pending or if disposed.
  void flush() {
    if (_isDisposed) return;
    final action = _pendingAction;
    _clearTimersAndPending();
    action?.call();
  }

  /// Cancels any active timers and discards any pending trailing action.
  void cancel() {
    if (_isDisposed) return;
    _clearTimersAndPending();
  }

  /// Releases all resources and cancels any active timers.
  ///
  /// Subsequent calls to [run], [flush], [cancel], or [dispose] are safe
  /// no-ops.
  void dispose() {
    if (_isDisposed) return;
    _clearTimersAndPending();
    _isDisposed = true;
  }

  void _onTimerComplete() {
    if (_isDisposed) return;
    final action = _pendingAction;
    _clearTimersAndPending();
    action?.call();
  }

  void _onMaxWaitComplete() {
    if (_isDisposed) return;
    final action = _pendingAction;
    _clearTimersAndPending();
    action?.call();
  }

  void _clearTimersAndPending() {
    _timer?.cancel();
    _timer = null;
    _maxWaitTimer?.cancel();
    _maxWaitTimer = null;
    _pendingAction = null;
  }
}
