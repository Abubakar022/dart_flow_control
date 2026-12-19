// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:math';

import 'package:dart_flow_control/dart_flow_control.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('randomized stress simulation across all core controllers', (
    tester,
  ) async {
    final rng = Random(42);
    var now = DateTime(2026, 1, 1, 12, 0, 0);

    final debouncer = Debouncer(
      duration: const Duration(milliseconds: 80),
      maxWait: const Duration(milliseconds: 200),
      leading: true,
      trailing: true,
    );
    final throttler = Throttler(
      duration: const Duration(milliseconds: 100),
      leading: true,
      trailing: true,
      clock: () => now,
    );
    final slidingLimiter = RateLimiter(
      maxCalls: 5,
      duration: const Duration(milliseconds: 300),
      strategy: RateLimitStrategy.slidingWindow,
      clock: () => now,
    );
    final tokenLimiter = RateLimiter(
      maxCalls: 5,
      duration: const Duration(milliseconds: 300),
      strategy: RateLimitStrategy.tokenBucket,
      clock: () => now,
    );
    final runner = AsyncLatestRunner<int>();

    var debouncedExecutions = 0;
    var throttledExecutions = 0;
    var slidingAllowed = 0;
    var tokenAllowed = 0;
    var asyncResolved = 0;
    var asyncSuperseded = 0;

    for (var step = 0; step < 250; step++) {
      final deltaMs = rng.nextInt(40) + 5;
      now = now.add(Duration(milliseconds: deltaMs));
      await tester.pump(Duration(milliseconds: deltaMs));

      debouncer.run(() => debouncedExecutions++);
      if (step % 37 == 0) {
        debouncer.flush();
      } else if (step % 53 == 0) {
        debouncer.cancel();
      }

      throttler.run(() => throttledExecutions++);
      if (step % 61 == 0) {
        throttler.reset();
      }

      if (slidingLimiter.run(() => slidingAllowed++).allowed) {
        // Allowed
      }
      if (tokenLimiter.run(() => tokenAllowed++).allowed) {
        // Allowed
      }

      final delayMs = rng.nextInt(120) + 10;
      unawaited(
        runner
            .run(() async {
              await Future<void>.delayed(Duration(milliseconds: delayMs));
              return step;
            })
            .then((value) {
              if (value == null) {
                asyncSuperseded++;
              } else {
                asyncResolved++;
              }
            }),
      );
    }

    // Drain all remaining timers and in-flight futures.
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));

    debouncer.dispose();
    throttler.dispose();
    slidingLimiter.dispose();
    tokenLimiter.dispose();
    runner.dispose();

    print('=== dart_flow_control Stress Simulation Summary ===');
    print('Steps executed      : 250');
    print('Debouncer runs      : $debouncedExecutions');
    print('Throttler runs      : $throttledExecutions');
    print('SlidingWindow allow : $slidingAllowed');
    print('TokenBucket allow   : $tokenAllowed');
    print(
      'AsyncLatest resolved: $asyncResolved (superseded: $asyncSuperseded)',
    );

    expect(debouncedExecutions, greaterThan(0));
    expect(throttledExecutions, greaterThan(0));
    expect(slidingAllowed, greaterThan(0));
    expect(tokenAllowed, greaterThan(0));
    expect(asyncResolved, greaterThan(0));
    expect(asyncResolved + asyncSuperseded, 250);
  });
}
