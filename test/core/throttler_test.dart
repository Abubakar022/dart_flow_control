import 'package:dart_flow_control/dart_flow_control.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Throttler', () {
    test('throws ArgumentError on negative duration', () {
      expect(
        () => Throttler(duration: const Duration(milliseconds: -1)),
        throwsArgumentError,
      );
    });

    testWidgets(
      'leading throttle blocks rapid taps and tracks remainingCooldown',
      (tester) async {
        var now = DateTime(2026, 1, 1, 12, 0, 0);
        final throttler = Throttler(
          duration: const Duration(milliseconds: 500),
          clock: () => now,
        );
        final calls = <int>[];

        expect(throttler.isCoolingDown, isFalse);
        expect(throttler.remainingCooldown, Duration.zero);

        throttler.run(() => calls.add(1));
        expect(calls, [1]);
        expect(throttler.isCoolingDown, isTrue);
        expect(throttler.remainingCooldown, const Duration(milliseconds: 500));

        now = now.add(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));
        throttler.run(() => calls.add(2));
        expect(calls, [1]);
        expect(throttler.remainingCooldown, const Duration(milliseconds: 300));

        now = now.add(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(throttler.isCoolingDown, isFalse);
        expect(throttler.remainingCooldown, Duration.zero);

        throttler.run(() => calls.add(3));
        expect(calls, [1, 3]);

        await tester.pump(const Duration(milliseconds: 500));
        throttler.dispose();
      },
    );

    testWidgets('trailing only queues latest action until cooldown completes', (
      tester,
    ) async {
      var now = DateTime(2026, 1, 1);
      final throttler = Throttler(
        duration: const Duration(milliseconds: 400),
        leading: false,
        trailing: true,
        clock: () => now,
      );
      final calls = <int>[];

      throttler.run(() => calls.add(1));
      throttler.run(() => calls.add(2));
      expect(calls, isEmpty);
      expect(throttler.isCoolingDown, isTrue);

      now = now.add(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, [2]);
      expect(throttler.isCoolingDown, isTrue);

      now = now.add(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(throttler.isCoolingDown, isFalse);

      throttler.dispose();
    });

    testWidgets(
      'leading and trailing executes first immediately and latest after',
      (tester) async {
        var now = DateTime(2026, 1, 1);
        final throttler = Throttler(
          duration: const Duration(milliseconds: 300),
          leading: true,
          trailing: true,
          clock: () => now,
        );
        final calls = <int>[];

        throttler.run(() => calls.add(1));
        expect(calls, [1]);

        throttler.run(() => calls.add(2));
        throttler.run(() => calls.add(3));
        expect(calls, [1]);

        now = now.add(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(calls, [1, 3]);

        now = now.add(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(throttler.isCoolingDown, isFalse);

        throttler.dispose();
      },
    );

    testWidgets('reset clears cooldown and pending action', (tester) async {
      final throttler = Throttler(
        duration: const Duration(milliseconds: 500),
        leading: true,
        trailing: true,
      );
      final calls = <int>[];

      throttler.run(() => calls.add(1));
      throttler.run(() => calls.add(2));
      expect(throttler.isCoolingDown, isTrue);

      throttler.reset();
      expect(throttler.isCoolingDown, isFalse);
      expect(throttler.remainingCooldown, Duration.zero);

      await tester.pump(const Duration(seconds: 1));
      expect(calls, [1]);

      throttler.run(() => calls.add(3));
      expect(calls, [1, 3]);

      await tester.pump(const Duration(milliseconds: 500));
      throttler.dispose();
    });

    testWidgets('dispose cancels timers and ignores subsequent calls', (
      tester,
    ) async {
      final throttler = Throttler(
        duration: const Duration(milliseconds: 500),
        leading: false,
        trailing: true,
      );
      var count = 0;

      throttler.run(() => count++);
      throttler.dispose();
      expect(throttler.isDisposed, isTrue);
      expect(throttler.isCoolingDown, isFalse);
      expect(throttler.remainingCooldown, Duration.zero);

      throttler.run(() => count++);
      throttler.reset();
      throttler.dispose();

      await tester.pump(const Duration(seconds: 1));
      expect(count, 0);
    });
  });
}
