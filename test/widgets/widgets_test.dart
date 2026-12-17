import 'dart:async';

import 'package:dart_flow_control/dart_flow_control.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget harness(Widget child) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: child,
    );
  }

  group('DebouncedBuilder', () {
    testWidgets('debounces rapid value changes and notifies onDebounced',
        (tester) async {
      final committed = <String>[];
      var currentValue = 'a';

      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, setState) {
              return Column(
                children: [
                  DebouncedBuilder<String>(
                    value: currentValue,
                    duration: const Duration(milliseconds: 300),
                    onDebounced: committed.add,
                    builder: (context, value) => Text('debounced:$value'),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => currentValue = 'ab'),
                    child: const Text('step1'),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => currentValue = 'abc'),
                    child: const Text('step2'),
                  ),
                ],
              );
            },
          ),
        ),
      );

      expect(find.text('debounced:a'), findsOneWidget);

      await tester.tap(find.text('step1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('debounced:a'), findsOneWidget);

      await tester.tap(find.text('step2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('debounced:a'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('debounced:abc'), findsOneWidget);
      expect(committed, ['abc']);
    });

    testWidgets('unmounting while pending disposes cleanly without errors',
        (tester) async {
      var value = 'initial';

      await tester.pumpWidget(
        harness(
          DebouncedBuilder<String>(
            value: value,
            duration: const Duration(milliseconds: 300),
            builder: (context, v) => Text(v),
          ),
        ),
      );

      value = 'updated';
      await tester.pumpWidget(
        harness(
          DebouncedBuilder<String>(
            value: value,
            duration: const Duration(milliseconds: 300),
            builder: (context, v) => Text(v),
          ),
        ),
      );

      // Unmount before 300ms timer fires.
      await tester.pumpWidget(harness(const SizedBox.shrink()));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    });

    testWidgets('recreates debouncer when configuration changes',
        (tester) async {
      await tester.pumpWidget(
        harness(
          DebouncedBuilder<String>(
            value: 'a',
            duration: const Duration(milliseconds: 300),
            builder: (context, v) => Text(v),
          ),
        ),
      );

      await tester.pumpWidget(
        harness(
          DebouncedBuilder<String>(
            value: 'b',
            duration: const Duration(milliseconds: 100),
            builder: (context, v) => Text(v),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('b'), findsOneWidget);
    });
  });

  group('ThrottledTap', () {
    testWidgets('blocks double-taps and exposes cooldown state', (tester) async {
      var tapCount = 0;

      await tester.pumpWidget(
        harness(
          ThrottledTap(
            duration: const Duration(milliseconds: 500),
            tickInterval: const Duration(milliseconds: 100),
            onTap: () => tapCount++,
            builder: (context, trigger, isCoolingDown, remaining) {
              return GestureDetector(
                onTap: trigger,
                child: Text(isCoolingDown ? 'cooling' : 'ready'),
              );
            },
          ),
        ),
      );

      expect(find.text('ready'), findsOneWidget);

      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      expect(tapCount, 1);
      expect(find.text('cooling'), findsOneWidget);

      // Rapid second tap during cooldown is ignored.
      await tester.tap(find.byType(GestureDetector));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapCount, 1);
      expect(find.text('cooling'), findsOneWidget);

      // After cooldown expires, state returns to ready.
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('ready'), findsOneWidget);

      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      expect(tapCount, 2);

      // Pump remaining cooldown so no pending timers remain at test end.
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('passes null trigger when onTap is null and disposes cleanly',
        (tester) async {
      await tester.pumpWidget(
        harness(
          ThrottledTap(
            onTap: null,
            builder: (context, trigger, isCoolingDown, remaining) {
              return Text(trigger == null ? 'disabled' : 'enabled');
            },
          ),
        ),
      );

      expect(find.text('disabled'), findsOneWidget);

      // Mount with active tap, trigger cooldown, then unmount mid-cooldown.
      await tester.pumpWidget(
        harness(
          ThrottledTap(
            duration: const Duration(milliseconds: 500),
            onTap: () {},
            builder: (context, trigger, isCoolingDown, remaining) {
              return GestureDetector(
                onTap: trigger,
                child: const Text('tap'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.byType(GestureDetector));
      await tester.pump();

      await tester.pumpWidget(harness(const SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });

  group('AsyncSearchState & AsyncSearchController', () {
    test('AsyncSearchState equality, hashCode, getters, and toString', () {
      const idle = AsyncSearchState<int>.idle();
      const loading = AsyncSearchState<int>.loading(query: 'fl', data: 1);
      const dataA = AsyncSearchState<int>.data(query: 'fl', data: 42);
      const dataB = AsyncSearchState<int>.data(query: 'fl', data: 42);
      const err = AsyncSearchState<int>.error(
        query: 'fl',
        error: 'boom',
        data: 1,
      );

      expect(idle.isIdle, isTrue);
      expect(loading.isLoading, isTrue);
      expect(dataA.hasData, isTrue);
      expect(err.hasError, isTrue);
      expect(dataA, equals(dataB));
      expect(dataA.hashCode, equals(dataB.hashCode));
      expect(dataA, isNot(equals(err)));
      expect(dataA.toString(), contains('AsyncSearchState<int>'));
    });

    testWidgets('debounces queries and discards stale out-of-order responses',
        (tester) async {
      final completers = <String, Completer<String>>{};
      final controller = AsyncSearchController<String>(
        debounceDuration: const Duration(milliseconds: 300),
        onSearch: (query) {
          final c = Completer<String>();
          completers[query] = c;
          return c.future;
        },
      );

      expect(controller.value.isIdle, isTrue);

      // User types 'a' -> debounced; then types 'ab' before 300ms.
      controller.search(' a ');
      expect(controller.value.isLoading, isTrue);
      expect(controller.value.query, 'a');

      await tester.pump(const Duration(milliseconds: 100));
      controller.search('ab');
      expect(controller.value.query, 'ab');

      // After 300ms, only 'ab' fires.
      await tester.pump(const Duration(milliseconds: 300));
      expect(completers.keys, ['ab']);

      // User types 'abc' and waits 300ms -> 'abc' fires while 'ab' is still
      // in flight.
      controller.search('abc');
      await tester.pump(const Duration(milliseconds: 300));
      expect(completers.keys, ['ab', 'abc']);

      // 'abc' completes first!
      completers['abc']!.complete('Result ABC');
      await tester.pump();
      expect(controller.value.hasData, isTrue);
      expect(controller.value.data, 'Result ABC');

      // Stale 'ab' completes later -> must NOT overwrite 'Result ABC'.
      completers['ab']!.complete('Stale AB');
      await tester.pump();
      expect(controller.value.data, 'Result ABC');
      expect(controller.value.query, 'abc');

      controller.dispose();
    });

    testWidgets('handles empty queries, clear, searchNow, and errors',
        (tester) async {
      final controller = AsyncSearchController<List<String>>(
        debounceDuration: const Duration(milliseconds: 200),
        onSearch: (query) async {
          if (query == 'fail') throw StateError('network error');
          return ['item:$query'];
        },
      );

      // Empty query resets to idle.
      controller.search('   ');
      expect(controller.value.isIdle, isTrue);

      // Immediate search bypasses debounce.
      controller.searchNow('dart');
      await tester.pump();
      expect(controller.value.hasData, isTrue);
      expect(controller.value.data, ['item:dart']);

      // Error state preserves previous data.
      controller.searchNow('fail');
      await tester.pump();
      expect(controller.value.hasError, isTrue);
      expect(controller.value.data, ['item:dart']);

      // Clear resets to idle.
      controller.clear();
      expect(controller.value.isIdle, isTrue);

      // Post-dispose calls are safe no-ops.
      controller.dispose();
      expect(controller.isDisposed, isTrue);
      controller.search('after');
      controller.searchNow('after');
      controller.clear();
      controller.dispose();
    });
  });
}
