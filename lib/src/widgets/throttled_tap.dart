import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/throttler.dart';

/// Builder signature for [ThrottledTap].
///
/// - [trigger] invokes the throttled tap handler (or is `null` if [ThrottledTap.onTap]
///   is `null`).
/// - [isCoolingDown] indicates whether the cooldown window is currently active.
/// - [remainingCooldown] reports how much cooldown time remains.
typedef ThrottledTapBuilder = Widget Function(
  BuildContext context,
  VoidCallback? trigger,
  bool isCoolingDown,
  Duration remainingCooldown,
);

/// A lifecycle-aware widget that protects actions (such as payment or form
/// submissions) from accidental double-taps.
///
/// Exposes [isCoolingDown] and [remainingCooldown] to [builder] so the UI can
/// show a disabled state or countdown timer without manual timer management.
///
/// ```dart
/// ThrottledTap(
///   duration: const Duration(seconds: 2),
///   onTap: () => submitPayment(),
///   builder: (context, trigger, isCoolingDown, remaining) {
///     return ElevatedButton(
///       onPressed: isCoolingDown ? null : trigger,
///       child: Text(
///         isCoolingDown
///             ? 'Wait ${remaining.inMilliseconds}ms'
///             : 'Pay Now',
///       ),
///     );
///   },
/// )
/// ```
class ThrottledTap extends StatefulWidget {
  /// Creates a [ThrottledTap] double-tap protector.
  const ThrottledTap({
    super.key,
    required this.onTap,
    required this.builder,
    this.duration = const Duration(milliseconds: 500),
    this.leading = true,
    this.trailing = false,
    this.tickInterval = const Duration(milliseconds: 100),
  });

  /// The callback to execute when a tap is accepted.
  final VoidCallback? onTap;

  /// Builds the child widget using the throttled trigger and cooldown state.
  final ThrottledTapBuilder builder;

  /// The cooldown duration enforced between accepted taps.
  final Duration duration;

  /// Whether to execute immediately on the leading tap.
  final bool leading;

  /// Whether to execute a queued trailing tap after cooldown ends.
  final bool trailing;

  /// How often to refresh [remainingCooldown] in the UI while cooling down.
  final Duration tickInterval;

  @override
  State<ThrottledTap> createState() => _ThrottledTapState();
}

class _ThrottledTapState extends State<ThrottledTap> {
  late Throttler _throttler;
  Timer? _uiTicker;

  @override
  void initState() {
    super.initState();
    _throttler = _createThrottler();
  }

  @override
  void didUpdateWidget(covariant ThrottledTap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration ||
        widget.leading != oldWidget.leading ||
        widget.trailing != oldWidget.trailing) {
      _stopTicker();
      _throttler.dispose();
      _throttler = _createThrottler();
    }
  }

  Throttler _createThrottler() {
    return Throttler(
      duration: widget.duration,
      leading: widget.leading,
      trailing: widget.trailing,
    );
  }

  void _handleTap() {
    final callback = widget.onTap;
    if (callback == null) return;

    final wasCoolingDown = _throttler.isCoolingDown;
    _throttler.run(() {
      if (!mounted) return;
      callback();
    });

    if (!wasCoolingDown && _throttler.isCoolingDown) {
      _startTicker();
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _startTicker() {
    _stopTicker();
    if (widget.tickInterval <= Duration.zero) return;
    _uiTicker = Timer.periodic(widget.tickInterval, (_) {
      if (!mounted) {
        _stopTicker();
        return;
      }
      if (!_throttler.isCoolingDown) {
        _stopTicker();
      }
      setState(() {});
    });
  }

  void _stopTicker() {
    _uiTicker?.cancel();
    _uiTicker = null;
  }

  @override
  void dispose() {
    _stopTicker();
    _throttler.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trigger = widget.onTap == null ? null : _handleTap;
    return widget.builder(
      context,
      trigger,
      _throttler.isCoolingDown,
      _throttler.remainingCooldown,
    );
  }
}
