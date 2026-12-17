import 'dart:async';

/// Coordinates asynchronous operations so that only the most recently started
/// task resolves with its result, preventing out-of-order race conditions.
///
/// If Task A is in flight and Task B is started before Task A finishes, Task A
/// is superseded: its pending future resolves immediately with `null`, and its
/// eventual completion or error is silently discarded so it can never overwrite
/// Task B.
///
/// ```dart
/// final runner = AsyncLatestRunner<List<String>>();
///
/// final results = await runner.run(() => api.search(query));
/// if (results != null) {
///   // Guaranteed to belong to the latest call.
/// }
/// ```
class AsyncLatestRunner<T> {
  int _latestToken = 0;
  Completer<T?>? _activeCompleter;
  bool _isRunning = false;
  bool _isDisposed = false;

  /// Whether a task is currently in flight and has not been superseded or
  /// cancelled.
  bool get isRunning => _isRunning;

  /// Whether this runner has been disposed.
  bool get isDisposed => _isDisposed;

  /// Executes [task], superseding any previously running task.
  ///
  /// Returns the result of [task] if it is still the latest task when it
  /// completes, or `null` if it was superseded by a newer [run], cancelled via
  /// [cancel], or if [dispose] was called.
  ///
  /// Errors thrown by [task] are forwarded only if [task] is still the latest
  /// active task; stale task errors are discarded.
  Future<T?> run(Future<T> Function() task) {
    if (_isDisposed) {
      return Future<T?>.value(null);
    }

    _supersedeCurrent();

    final token = ++_latestToken;
    final completer = Completer<T?>();
    _activeCompleter = completer;
    _isRunning = true;

    Future<T>.sync(task).then(
      (value) {
        if (_isDisposed || token != _latestToken) return;
        _isRunning = false;
        _activeCompleter = null;
        if (!completer.isCompleted) {
          completer.complete(value);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (_isDisposed || token != _latestToken) return;
        _isRunning = false;
        _activeCompleter = null;
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      },
    );

    return completer.future;
  }

  /// Cancels any currently in-flight task, resolving its awaited future with
  /// `null` and discarding its eventual result or error.
  void cancel() {
    if (_isDisposed) return;
    _latestToken++;
    _supersedeCurrent();
  }

  /// Cancels any in-flight task and marks this runner as disposed.
  ///
  /// Subsequent calls to [run], [cancel], or [dispose] are safe no-ops.
  void dispose() {
    if (_isDisposed) return;
    _latestToken++;
    _supersedeCurrent();
    _isDisposed = true;
  }

  void _supersedeCurrent() {
    _isRunning = false;
    final previous = _activeCompleter;
    _activeCompleter = null;
    if (previous != null && !previous.isCompleted) {
      previous.complete(null);
    }
  }
}
