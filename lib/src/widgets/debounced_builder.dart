import 'package:flutter/widgets.dart';

import '../core/debouncer.dart';

/// A signature for building a widget from a debounced [value].
typedef DebouncedWidgetBuilder<T> = Widget Function(
  BuildContext context,
  T value,
);

/// A lifecycle-aware widget that debounces changes to [value] before
/// rebuilding with [builder].
///
/// Automatically disposes its internal [Debouncer] when unmounted, preventing
/// `setState() called after dispose()` errors.
///
/// ```dart
/// DebouncedBuilder<String>(
///   value: _rawQuery,
///   duration: const Duration(milliseconds: 300),
///   builder: (context, debouncedQuery) {
///     return Text('Searching for: $debouncedQuery');
///   },
/// )
/// ```
class DebouncedBuilder<T> extends StatefulWidget {
  /// Creates a [DebouncedBuilder] that debounces updates to [value].
  const DebouncedBuilder({
    super.key,
    required this.value,
    required this.duration,
    required this.builder,
    this.leading = false,
    this.trailing = true,
    this.maxWait,
    this.onDebounced,
  });

  /// The incoming value to debounce.
  final T value;

  /// The quiet period to wait before propagating a new [value].
  final Duration duration;

  /// Builder invoked with the latest debounced value.
  final DebouncedWidgetBuilder<T> builder;

  /// Whether to emit immediately on the leading edge of a burst.
  final bool leading;

  /// Whether to emit on the trailing edge after [duration].
  final bool trailing;

  /// Optional maximum delay before forcing an update during continuous edits.
  final Duration? maxWait;

  /// Optional callback invoked whenever a debounced value is committed.
  final ValueChanged<T>? onDebounced;

  @override
  State<DebouncedBuilder<T>> createState() => _DebouncedBuilderState<T>();
}

class _DebouncedBuilderState<T> extends State<DebouncedBuilder<T>> {
  late Debouncer _debouncer;
  late T _debouncedValue;

  @override
  void initState() {
    super.initState();
    _debouncedValue = widget.value;
    _debouncer = _createDebouncer();
  }

  @override
  void didUpdateWidget(covariant DebouncedBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration ||
        widget.leading != oldWidget.leading ||
        widget.trailing != oldWidget.trailing ||
        widget.maxWait != oldWidget.maxWait) {
      _debouncer.dispose();
      _debouncer = _createDebouncer();
    }

    if (widget.value != oldWidget.value) {
      final nextValue = widget.value;
      _debouncer.run(() {
        if (!mounted) return;
        setState(() {
          _debouncedValue = nextValue;
        });
        widget.onDebounced?.call(nextValue);
      });
    }
  }

  Debouncer _createDebouncer() {
    return Debouncer(
      duration: widget.duration,
      leading: widget.leading,
      trailing: widget.trailing,
      maxWait: widget.maxWait,
    );
  }

  @override
  void dispose() {
    _debouncer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, _debouncedValue);
  }
}
