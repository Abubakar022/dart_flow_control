import 'package:dart_flow_control/dart_flow_control.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RateLimitResult', () {
    test('supports value equality, hashCode, and toString', () {
      const a = RateLimitResult(
        allowed: true,
        remainingQuota: 2,
        retryAfter: Duration.zero,
      );
      const b = RateLimitResult(
        allowed: true,
        remainingQuota: 2,
        retryAfter: Duration.zero,
      );
      const c = RateLimitResult(
        allowed: false,
        remainingQuota: 0,
        retryAfter: Duration(seconds: 1),
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('allowed: true'));
    });
  });

  group('RateLimiter', () {
    test('throws ArgumentError for invalid maxCalls or duration', () {
      expect(
        () => RateLimiter(maxCalls: 0, duration: const Duration(seconds: 1)),
        throwsArgumentError,
      );
      expect(
        () => RateLimiter(maxCalls: 3, duration: Duration.zero),
        throwsArgumentError,
      );
    });

    test('slidingWindow enforces cap and opens slots as window slides', () {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final limiter = RateLimiter(
        maxCalls: 3,
        duration: const Duration(seconds: 10),
        strategy: RateLimitStrategy.slidingWindow,
        clock: () => now,
      );

      var executed = 0;
      expect(limiter.remainingQuota, 3);
      expect(limiter.retryAfter, Duration.zero);

      expect(limiter.run(() => executed++).allowed, isTrue);
      now = now.add(const Duration(seconds: 2));
      expect(limiter.run(() => executed++).allowed, isTrue);
      now = now.add(const Duration(seconds: 2));
      final third = limiter.run(() => executed++);
      expect(third.allowed, isTrue);
      expect(third.remainingQuota, 0);
      expect(executed, 3);

      // At t=4s, 4th call is denied; oldest call was at t=0s, so retryAfter=6s.
      final denied = limiter.run(() => executed++);
      expect(denied.allowed, isFalse);
      expect(denied.remainingQuota, 0);
      expect(denied.retryAfter, const Duration(seconds: 6));
      expect(limiter.retryAfter, const Duration(seconds: 6));
      expect(executed, 3);

      // Advance to t=10s: oldest call at t=0s expires, 1 slot opens.
      now = now.add(const Duration(seconds: 6));
      expect(limiter.remainingQuota, 1);
      expect(limiter.retryAfter, Duration.zero);
      expect(limiter.run(() => executed++).allowed, isTrue);
      expect(executed, 4);

      limiter.dispose();
    });

    test('tokenBucket refills continuously and caps at maxCalls', () {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final limiter = RateLimiter(
        maxCalls: 4,
        duration: const Duration(seconds: 4), // 1 token/sec
        strategy: RateLimitStrategy.tokenBucket,
        clock: () => now,
      );

      expect(limiter.remainingQuota, 4);
      for (var i = 0; i < 4; i++) {
        expect(limiter.tryAcquire().allowed, isTrue);
      }
      expect(limiter.remainingQuota, 0);

      final denied = limiter.tryAcquire();
      expect(denied.allowed, isFalse);
      expect(denied.retryAfter, const Duration(seconds: 1));
      expect(limiter.retryAfter, const Duration(seconds: 1));

      // Advance 500ms -> 0.5 tokens (still < 1).
      now = now.add(const Duration(milliseconds: 500));
      expect(limiter.remainingQuota, 0);
      expect(limiter.retryAfter, const Duration(milliseconds: 500));

      // Advance another 1500ms -> total 2.0 tokens.
      now = now.add(const Duration(milliseconds: 1500));
      expect(limiter.remainingQuota, 2);
      expect(limiter.retryAfter, Duration.zero);

      // Advance 10 seconds -> capped at 4.
      now = now.add(const Duration(seconds: 10));
      expect(limiter.remainingQuota, 4);

      limiter.dispose();
    });

    test('reset restores quota and dispose makes calls safe no-ops', () {
      final now = DateTime(2026, 1, 1);
      final limiter = RateLimiter(
        maxCalls: 2,
        duration: const Duration(seconds: 10),
        clock: () => now,
      );

      expect(limiter.tryAcquire().allowed, isTrue);
      expect(limiter.tryAcquire().allowed, isTrue);
      expect(limiter.tryAcquire().allowed, isFalse);

      limiter.reset();
      expect(limiter.remainingQuota, 2);

      limiter.dispose();
      expect(limiter.isDisposed, isTrue);
      expect(limiter.remainingQuota, 0);
      expect(limiter.retryAfter, Duration.zero);

      var ran = false;
      final afterDispose = limiter.run(() => ran = true);
      expect(afterDispose.allowed, isFalse);
      expect(ran, isFalse);

      limiter.reset();
      limiter.dispose();
    });
  });
}
