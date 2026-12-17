import 'package:dart_flow_control/dart_flow_control.dart';
import 'package:flutter/widgets.dart';

void main() {
  runApp(const FlowControlExampleApp());
}

/// Example application showcasing:
/// 1. Race-condition-free live search bar ([AsyncSearchController])
/// 2. Double-tap-proof payment button with cooldown UI ([ThrottledTap])
/// 3. Rate-limited action button showing remaining quota ([RateLimiter])
class FlowControlExampleApp extends StatelessWidget {
  /// Creates the root example application.
  const FlowControlExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      color: const Color(0xFF0F172A),
      home: const FlowControlDemoPage(),
    );
  }
}

/// Interactive demo page for `dart_flow_control`.
class FlowControlDemoPage extends StatefulWidget {
  /// Creates the demo page.
  const FlowControlDemoPage({super.key});

  @override
  State<FlowControlDemoPage> createState() => _FlowControlDemoPageState();
}

class _FlowControlDemoPageState extends State<FlowControlDemoPage> {
  static const _catalog = <String>[
    'Dart Concurrency',
    'Debouncer',
    'Throttler',
    'RateLimiter',
    'AsyncLatestRunner',
    'Flutter Widgets',
    'Stream Flow Control',
  ];

  late final AsyncSearchController<List<String>> _searchController;
  late final TextEditingController _textController;
  late final FocusNode _focusNode;
  late final RateLimiter _rateLimiter;

  int _paymentCount = 0;
  String _rateLimitMessage = 'Quota available: 3 / 3';

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _focusNode = FocusNode();
    _searchController = AsyncSearchController<List<String>>(
      debounceDuration: const Duration(milliseconds: 300),
      onSearch: (query) async {
        // Simulate variable network latency to prove out-of-order safety.
        final latency = query.length.isEven
            ? const Duration(milliseconds: 500)
            : const Duration(milliseconds: 150);
        await Future<void>.delayed(latency);
        return _catalog
            .where((item) => item.toLowerCase().contains(query.toLowerCase()))
            .toList();
      },
    );
    _rateLimiter = RateLimiter(
      maxCalls: 3,
      duration: const Duration(seconds: 5),
      strategy: RateLimitStrategy.slidingWindow,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _textController.dispose();
    _focusNode.dispose();
    _rateLimiter.dispose();
    super.dispose();
  }

  void _triggerRateLimitedAction() {
    final result = _rateLimiter.run(() {
      setState(() {
        _rateLimitMessage =
            'Action accepted! Remaining quota: ${_rateLimiter.remainingQuota}';
      });
    });

    if (!result.allowed) {
      setState(() {
        _rateLimitMessage =
            'Rate limited! Retry in ${result.retryAfter.inMilliseconds}ms';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF8FAFC),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'dart_flow_control Demo',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 20),

          // 1. Race-condition-free live search bar
          const Text(
            '1. Live Search (Debounced + Latest-Only)',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              border: Border.all(color: const Color(0xFFCBD5E1)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: EditableText(
              controller: _textController,
              focusNode: _focusNode,
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 16),
              cursorColor: const Color(0xFF2563EB),
              backgroundCursorColor: const Color(0xFFE2E8F0),
              onChanged: _searchController.search,
            ),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<AsyncSearchState<List<String>>>(
            valueListenable: _searchController,
            builder: (context, state, _) {
              if (state.isIdle) {
                return const Text(
                  'Type to search...',
                  style: TextStyle(color: Color(0xFF64748B)),
                );
              }
              if (state.isLoading) {
                return Text(
                  'Searching "${state.query}"...',
                  style: const TextStyle(color: Color(0xFF2563EB)),
                );
              }
              if (state.hasError) {
                return Text(
                  'Error: ${state.error}',
                  style: const TextStyle(color: Color(0xFFDC2626)),
                );
              }
              final items = state.data ?? const <String>[];
              return Text(
                'Results (${items.length}): ${items.join(', ')}',
                style: const TextStyle(color: Color(0xFF0F172A)),
              );
            },
          ),
          const SizedBox(height: 24),

          // 2. Double-tap-proof payment button
          const Text(
            '2. Double-Tap-Proof Payment Button',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 8),
          ThrottledTap(
            duration: const Duration(seconds: 2),
            onTap: () => setState(() => _paymentCount++),
            builder: (context, trigger, isCoolingDown, remaining) {
              return GestureDetector(
                onTap: isCoolingDown ? null : trigger,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isCoolingDown
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF16A34A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isCoolingDown
                        ? 'Cooling down (${remaining.inMilliseconds}ms) — Paid $_paymentCount'
                        : 'Pay Now (Paid $_paymentCount)',
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),

          // 3. Rate-limited action button
          const Text(
            '3. Rate-Limited Action (3 calls / 5s)',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _triggerRateLimitedAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Send Event',
                style: TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _rateLimitMessage,
            style: const TextStyle(color: Color(0xFF334155)),
          ),
        ],
      ),
    );
  }
}
