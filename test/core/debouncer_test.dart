import 'package:dart_flow_control/dart_flow_control.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Debouncer', () {
    test('throws ArgumentError on negative duration or maxWait', () {
      expect(
        () => Debouncer(duration: const Duration(milliseconds: -1)),
        throwsArgumentError,
      );
      expect(
        () => Debouncer(
          duration: const Duration(milliseconds: 100),
          maxWait: const Duration(milliseconds: -5),
        ),
        throwsArgumentError,
      );
    });

    testWidgets('trailing edge collapses rapid calls', (tester) async {
      final debouncer = Debouncer(duration: const Duration(milliseconds: 300));
      final calls = <int>[];

      debouncer.run(() => calls.add(1));
      expect(debouncer.isPending, isTrue);
      expect(calls, isEmpty);

      await tester.pump(const Duration(milliseconds: 200));
      debouncer.run(() => calls.add(2));

      await tester.pump(const Duration(milliseconds: 200));
      expect(calls, isEmpty);

      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, [2]);
      expect(debouncer.isPending, isFalse);

      debouncer.dispose();
    });

    testWidgets('leading only executes immediately and ignores burst', (
      tester,
    ) async {
      final debouncer = Debouncer(
        duration: const Duration(milliseconds: 300),
        leading: true,
        trailing: false,
      );
      final calls = <int>[];

      debouncer.run(() => calls.add(1));
      expect(calls, [1]);
      expect(debouncer.isPending, isFalse);

      await tester.pump(const Duration(milliseconds: 100));
      debouncer.run(() => calls.add(2));
      expect(calls, [1]);

      await tester.pump(const Duration(milliseconds: 300));
      debouncer.run(() => calls.add(3));
      expect(calls, [1, 3]);

      await tester.pump(const Duration(milliseconds: 300));
      debouncer.dispose();
    });

    testWidgets(
      'leading and trailing executes first immediately and last after quiet',
      (tester) async {
        final debouncer = Debouncer(
          duration: const Duration(milliseconds: 300),
          leading: true,
          trailing: true,
        );
        final calls = <int>[];

        debouncer.run(() => calls.add(1));
        expect(calls, [1]);

        await tester.pump(const Duration(milliseconds: 100));
        debouncer.run(() => calls.add(2));
        debouncer.run(() => calls.add(3));
        expect(calls, [1]);
        expect(debouncer.isPending, isTrue);

        await tester.pump(const Duration(milliseconds: 300));
        expect(calls, [1, 3]);
        expect(debouncer.isPending, isFalse);

        debouncer.dispose();
      },
    );

    testWidgets('neither leading nor trailing is a safe no-op', (tester) async {
      final debouncer = Debouncer(
        duration: const Duration(milliseconds: 100),
        leading: false,
        trailing: false,
      );
      var count = 0;

      debouncer.run(() => count++);
      await tester.pump(const Duration(milliseconds: 200));
      expect(count, 0);
      expect(debouncer.isPending, isFalse);

      debouncer.dispose();
    });

    testWidgets('maxWait forces periodic execution during continuous burst', (
      tester,
    ) async {
      final debouncer = Debouncer(
        duration: const Duration(milliseconds: 300),
        maxWait: const Duration(milliseconds: 500),
      );
      final calls = <int>[];

      for (var i = 1; i <= 4; i++) {
        debouncer.run(() => calls.add(i));
        await tester.pump(const Duration(milliseconds: 150));
      }

      expect(calls, [4]);
      expect(debouncer.isPending, isFalse);

      debouncer.dispose();
    });

    testWidgets('flush executes pending action immediately and clears timers', (
      tester,
    ) async {
      final debouncer = Debouncer(duration: const Duration(milliseconds: 300));
      var count = 0;

      debouncer.flush();
      expect(count, 0);

      debouncer.run(() => count++);
      expect(debouncer.isPending, isTrue);

      debouncer.flush();
      expect(count, 1);
      expect(debouncer.isPending, isFalse);

      await tester.pump(const Duration(seconds: 1));
      expect(count, 1);

      debouncer.dispose();
    });

    testWidgets('cancel discards pending action without executing', (
      tester,
    ) async {
      final debouncer = Debouncer(duration: const Duration(milliseconds: 300));
      var count = 0;

      debouncer.run(() => count++);
      expect(debouncer.isPending, isTrue);

      debouncer.cancel();
      expect(debouncer.isPending, isFalse);

      await tester.pump(const Duration(seconds: 1));
      expect(count, 0);

      debouncer.dispose();
    });

    testWidgets('dispose cancels timers and makes subsequent calls no-ops', (
      tester,
    ) async {
      final debouncer = Debouncer(
        duration: const Duration(milliseconds: 300),
        maxWait: const Duration(milliseconds: 500),
      );
      var count = 0;

      debouncer.run(() => count++);
      debouncer.dispose();
      expect(debouncer.isDisposed, isTrue);
      expect(debouncer.isPending, isFalse);

      debouncer.run(() => count++);
      debouncer.flush();
      debouncer.cancel();
      debouncer.dispose();

      await tester.pump(const Duration(seconds: 2));
      expect(count, 0);
    });
  });
}
