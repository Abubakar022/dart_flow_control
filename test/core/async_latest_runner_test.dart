import 'dart:async';

import 'package:dart_flow_control/dart_flow_control.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AsyncLatestRunner', () {
    test('resolves single task and updates isRunning', () async {
      final runner = AsyncLatestRunner<String>();
      final completer = Completer<String>();

      expect(runner.isRunning, isFalse);
      final future = runner.run(() => completer.future);
      expect(runner.isRunning, isTrue);

      completer.complete('ok');
      expect(await future, 'ok');
      expect(runner.isRunning, isFalse);

      runner.dispose();
    });

    testWidgets(
      'discards stale slower Request A when faster Request B supersedes it',
      (tester) async {
        final runner = AsyncLatestRunner<String>();
        final results = <String?>[];
        String? finalDisplayed;

        // Request A takes 2000ms.
        unawaited(
          runner
              .run(() async {
                await Future<void>.delayed(const Duration(seconds: 2));
                return 'Response A';
              })
              .then((value) {
                results.add(value);
                if (value != null) finalDisplayed = value;
              }),
        );

        // Request B fires 300ms later and takes 200ms (finishes at 500ms).
        await tester.pump(const Duration(milliseconds: 300));
        unawaited(
          runner
              .run(() async {
                await Future<void>.delayed(const Duration(milliseconds: 200));
                return 'Response B';
              })
              .then((value) {
                results.add(value);
                if (value != null) finalDisplayed = value;
              }),
        );

        // At 500ms, Request B completes; Request A was already resolved with null.
        await tester.pump(const Duration(milliseconds: 200));
        expect(finalDisplayed, 'Response B');

        // At 2000ms, Request A's underlying future finishes and must be ignored.
        await tester.pump(const Duration(seconds: 2));
        expect(finalDisplayed, 'Response B');
        expect(results, [null, 'Response B']);

        runner.dispose();
      },
    );

    test(
      'discards errors from stale tasks and propagates latest task errors',
      () async {
        final runner = AsyncLatestRunner<String>();
        final completerA = Completer<String>();
        final completerB = Completer<String>();

        final futureA = runner.run(() => completerA.future);
        final futureB = runner.run(() => completerB.future);

        expect(await futureA, isNull);

        // Late error from stale task A must not throw uncaught error.
        completerA.completeError(StateError('stale error'));
        await Future<void>.delayed(Duration.zero);

        // Latest task B error is propagated.
        completerB.completeError(StateError('latest error'));
        await expectLater(futureB, throwsStateError);
        expect(runner.isRunning, isFalse);

        runner.dispose();
      },
    );

    test('handles synchronous throws cleanly', () async {
      final runner = AsyncLatestRunner<int>();

      await expectLater(
        runner.run(() => throw ArgumentError('sync boom')),
        throwsArgumentError,
      );
      expect(runner.isRunning, isFalse);

      runner.dispose();
    });

    test(
      'cancel resolves active task with null and ignores late completion',
      () async {
        final runner = AsyncLatestRunner<String>();
        final completer = Completer<String>();

        final future = runner.run(() => completer.future);
        expect(runner.isRunning, isTrue);

        runner.cancel();
        expect(runner.isRunning, isFalse);
        expect(await future, isNull);

        completer.complete('late');
        await Future<void>.delayed(Duration.zero);

        runner.dispose();
      },
    );

    test(
      'dispose prevents pending completer hangs and ignores new runs',
      () async {
        final runner = AsyncLatestRunner<String>();
        final completer = Completer<String>();

        final future = runner.run(() => completer.future);
        runner.dispose();

        expect(runner.isDisposed, isTrue);
        expect(runner.isRunning, isFalse);
        expect(await future, isNull);

        var invoked = false;
        final afterDispose = await runner.run(() async {
          invoked = true;
          return 'never';
        });
        expect(afterDispose, isNull);
        expect(invoked, isFalse);

        // Double dispose & cancel after dispose are safe no-ops.
        runner.cancel();
        runner.dispose();
      },
    );
  });
}
