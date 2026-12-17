import 'package:flutter/foundation.dart';

import '../core/async_latest_runner.dart';
import '../core/debouncer.dart';

/// The lifecycle phase of an [AsyncSearchState].
enum AsyncSearchStatus {
  /// No search is active (e.g. initial state or cleared query).
  idle,

  /// A debounced search is pending or an async request is in flight.
  loading,

  /// The latest search completed with [AsyncSearchState.data].
  data,

  /// The latest search failed with [AsyncSearchState.error].
  error,
}

/// Immutable state emitted by [AsyncSearchController].
@immutable
class AsyncSearchState<T> {
  const AsyncSearchState._({
    required this.status,
    required this.query,
    this.data,
    this.error,
    this.stackTrace,
  });

  /// Creates an idle state with no active search.
  const AsyncSearchState.idle({this.query = ''})
      : status = AsyncSearchStatus.idle,
        data = null,
        error = null,
        stackTrace = null;

  /// Creates a loading state for [query], optionally retaining prior [data].
  const AsyncSearchState.loading({
    required this.query,
    this.data,
  })  : status = AsyncSearchStatus.loading,
        error = null,
        stackTrace = null;

  /// Creates a data state for [query] with [data].
  const AsyncSearchState.data({
    required this.query,
    required T this.data,
  })  : status = AsyncSearchStatus.data,
        error = null,
        stackTrace = null;

  /// Creates an error state for [query] with [error] and optional [stackTrace].
  const AsyncSearchState.error({
    required this.query,
    required Object this.error,
    this.stackTrace,
    this.data,
  }) : status = AsyncSearchStatus.error;

  /// Current status of the search flow.
  final AsyncSearchStatus status;

  /// The query string associated with this state.
  final String query;

  /// The latest resolved search data, if any.
  final T? data;

  /// The error produced by the latest search, if [status] is
  /// [AsyncSearchStatus.error].
  final Object? error;

  /// The stack trace associated with [error], if available.
  final StackTrace? stackTrace;

  /// Whether [status] is [AsyncSearchStatus.idle].
  bool get isIdle => status == AsyncSearchStatus.idle;

  /// Whether [status] is [AsyncSearchStatus.loading].
  bool get isLoading => status == AsyncSearchStatus.loading;

  /// Whether [status] is [AsyncSearchStatus.data].
  bool get hasData => status == AsyncSearchStatus.data;

  /// Whether [status] is [AsyncSearchStatus.error].
  bool get hasError => status == AsyncSearchStatus.error;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AsyncSearchState<T> &&
        other.status == status &&
        other.query == query &&
        other.data == data &&
        other.error == error &&
        other.stackTrace == stackTrace;
  }

  @override
  int get hashCode => Object.hash(status, query, data, error, stackTrace);

  @override
  String toString() {
    return 'AsyncSearchState<$T>(status: $status, query: "$query", '
        'data: $data, error: $error)';
  }
}

/// A [ValueNotifier] controller that combines [Debouncer] and
/// [AsyncLatestRunner] to deliver race-condition-free live search states.
///
/// Rapidly typing updates are debounced, and out-of-order async responses from
/// earlier queries are automatically discarded so stale results never overwrite
/// newer queries.
///
/// ```dart
/// final controller = AsyncSearchController<List<String>>(
///   debounceDuration: const Duration(milliseconds: 300),
///   onSearch: (query) => api.searchUsers(query),
/// );
///
/// // Bind to a TextField:
/// TextField(onChanged: controller.search);
///
/// // Listen with ValueListenableBuilder:
/// ValueListenableBuilder<AsyncSearchState<List<String>>>(
///   valueListenable: controller,
///   builder: (context, state, _) {
///     if (state.isLoading) return const CircularProgressIndicator();
///     if (state.hasError) return Text('Error: ${state.error}');
///     final items = state.data ?? const [];
///     return ListView(...);
///   },
/// );
/// ```
class AsyncSearchController<T> extends ValueNotifier<AsyncSearchState<T>> {
  /// Creates an [AsyncSearchController] backed by [onSearch].
  AsyncSearchController({
    required Future<T> Function(String query) onSearch,
    Duration debounceDuration = const Duration(milliseconds: 300),
    Duration? maxWait,
    this.trimQuery = true,
    this.searchOnEmpty = false,
  })  : _onSearch = onSearch,
        _debouncer = Debouncer(
          duration: debounceDuration,
          maxWait: maxWait,
        ),
        _runner = AsyncLatestRunner<T>(),
        super(AsyncSearchState<T>.idle());

  final Future<T> Function(String query) _onSearch;
  final Debouncer _debouncer;
  final AsyncLatestRunner<T> _runner;

  /// Whether to trim leading and trailing whitespace from queries.
  final bool trimQuery;

  /// Whether an empty query should still trigger [onSearch] instead of
  /// resetting to [AsyncSearchStatus.idle].
  final bool searchOnEmpty;

  bool _isDisposed = false;

  /// Whether this controller has been disposed.
  bool get isDisposed => _isDisposed;

  /// Schedules a debounced search for [query].
  ///
  /// If [query] is empty (after optional trimming) and [searchOnEmpty] is
  /// `false`, any pending search is cancelled and the state resets to
  /// [AsyncSearchStatus.idle].
  ///
  /// Calling [search] after [dispose] is a safe no-op.
  void search(String query) {
    if (_isDisposed) return;

    final normalized = trimQuery ? query.trim() : query;
    if (normalized.isEmpty && !searchOnEmpty) {
      _debouncer.cancel();
      _runner.cancel();
      value = AsyncSearchState<T>.idle(query: normalized);
      return;
    }

    value = AsyncSearchState<T>.loading(
      query: normalized,
      data: value.data,
    );

    _debouncer.run(() {
      _executeSearch(normalized);
    });
  }

  /// Immediately executes a search for [query], bypassing the debounce delay.
  ///
  /// Calling [searchNow] after [dispose] is a safe no-op.
  void searchNow(String query) {
    if (_isDisposed) return;
    _debouncer.cancel();

    final normalized = trimQuery ? query.trim() : query;
    if (normalized.isEmpty && !searchOnEmpty) {
      _runner.cancel();
      value = AsyncSearchState<T>.idle(query: normalized);
      return;
    }

    value = AsyncSearchState<T>.loading(
      query: normalized,
      data: value.data,
    );
    _executeSearch(normalized);
  }

  /// Cancels any pending or in-flight search and resets state to idle.
  void clear() {
    if (_isDisposed) return;
    _debouncer.cancel();
    _runner.cancel();
    value = AsyncSearchState<T>.idle();
  }

  Future<void> _executeSearch(String query) async {
    if (_isDisposed) return;
    try {
      final result = await _runner.run(() => _onSearch(query));
      if (_isDisposed || result == null) return;
      value = AsyncSearchState<T>.data(query: query, data: result);
    } catch (error, stackTrace) {
      if (_isDisposed) return;
      value = AsyncSearchState<T>.error(
        query: query,
        error: error,
        stackTrace: stackTrace,
        data: value.data,
      );
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _debouncer.dispose();
    _runner.dispose();
    super.dispose();
  }
}
