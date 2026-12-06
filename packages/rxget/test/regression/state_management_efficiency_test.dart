import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  final count = 0.obs;
  @override
  void onClose() => count.close();
}

class Ctrl extends GetxController<_S> {
  @override
  final state = _S();
}

class Todo {
  bool done = false;
}

/// Calls [onBuild] while it is being built, i.e. mid-frame.
class DuringBuild extends StatelessWidget {
  const DuringBuild(this.onBuild, {super.key});
  final VoidCallback onBuild;

  @override
  Widget build(BuildContext context) {
    onBuild();
    return const SizedBox();
  }
}

void main() {
  tearDown(Get.resetInstance);

  group('workers', () {
    // Workers no longer use a stream, but keep 1.0.0 delivery timing: the
    // value is captured at the write and the callback runs in a microtask.
    test('ever delivers every change, in order, after the write', () async {
      final rx = 0.obs;
      final seen = <int>[];
      ever<int>(rx, seen.add);
      rx
        ..value = 1
        ..value = 2
        ..value =
            2 // unchanged: no call
        ..value = 3;
      expect(seen, isEmpty); // not yet: same timing as 1.0.0
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1, 2, 3]);
    });

    test('changes queued when a worker is disposed are dropped', () async {
      final rx = 0.obs;
      final seen = <int>[];
      final worker = ever<int>(rx, seen.add);
      rx.value = 1;
      await Future<void>.delayed(Duration.zero);
      rx.value = 2;
      worker.dispose();
      rx.value = 3;
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1]);
      expect(worker.disposed, isTrue);
    });

    test('once fires a single time', () async {
      final rx = 0.obs;
      final seen = <int>[];
      final worker = once<int>(rx, seen.add);
      rx
        ..value = 1
        ..value = 2;
      await Future<void>.delayed(Duration.zero);
      rx.value = 3;
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1]);
      expect(worker.disposed, isTrue);
    });

    test('everAll fires for each listener', () async {
      final a = 0.obs;
      final b = ''.obs;
      final seen = <Object?>[];
      final worker = everAll([a, b], seen.add);
      a.value = 1;
      b.value = 'x';
      await Future<void>.delayed(Duration.zero);
      worker.dispose();
      a.value = 2;
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1, 'x']);
    });

    test(
      'a throwing callback reports to its zone and keeps delivering',
      () async {
        final rx = 0.obs;
        final seen = <int>[];
        final errors = <Object>[];
        await runZonedGuarded(
          () async {
            ever<int>(rx, (v) {
              if (v == 1) {
                throw StateError('boom');
              }
              seen.add(v);
            });
            rx
              ..value = 1
              ..value = 2;
            await Future<void>.delayed(Duration.zero);
          },
          (e, _) => errors.add(e),
        );
        expect(errors.single, isA<StateError>());
        expect(seen, [2]);
      },
    );

    test(
      'with a condition, a throwing callback still keeps delivering',
      () async {
        final rx = 0.obs;
        final seen = <int>[];
        final errors = <Object>[];
        await runZonedGuarded(
          () async {
            ever<int>(
              rx,
              (v) {
                if (v == 2) {
                  throw StateError('boom');
                }
                seen.add(v);
              },
              condition: () => true,
            );
            rx
              ..value = 1
              ..value = 2
              ..value = 3;
            await Future<void>.delayed(Duration.zero);
          },
          (e, _) => errors.add(e),
        );
        expect(errors.single, isA<StateError>());
        expect(seen, [1, 3]);
      },
    );

    test('once whose callback throws reports it and stays disposed', () async {
      final rx = 0.obs;
      var calls = 0;
      final errors = <Object>[];
      late Worker worker;
      await runZonedGuarded(
        () async {
          worker = once<int>(rx, (_) {
            calls++;
            throw StateError('boom');
          });
          rx
            ..value = 1
            ..value = 2;
          await Future<void>.delayed(Duration.zero);
          rx.value = 3;
          await Future<void>.delayed(Duration.zero);
        },
        (e, _) => errors.add(e),
      );
      expect(calls, 1);
      expect(errors, hasLength(1));
      expect(worker.disposed, isTrue);
    });

    test('callbacks run in the zone the worker was created in', () async {
      final rx = 0.obs;
      Object? seenTag;
      runZoned(
        () => ever<int>(rx, (_) => seenTag = Zone.current[#tag]),
        zoneValues: {#tag: 'worker-zone'},
      );
      rx.value = 1; // written from the test zone
      await Future<void>.delayed(Duration.zero);
      expect(seenTag, 'worker-zone');
    });

    test(
      'two workers on one variable each see every change in order',
      () async {
        final rx = 0.obs;
        final a = <int>[];
        final b = <int>[];
        ever<int>(rx, a.add);
        ever<int>(rx, b.add);
        for (var i = 1; i <= 5; i++) {
          rx.value = i;
        }
        await Future<void>.delayed(Duration.zero);
        expect(a, [1, 2, 3, 4, 5]);
        expect(b, [1, 2, 3, 4, 5]);
      },
    );

    test('onDone still works (stream path)', () async {
      final rx = 0.obs;
      final seen = <int>[];
      var done = false;
      ever<int>(rx, seen.add, onDone: () => done = true);
      rx.value = 1;
      await Future<void>.delayed(Duration.zero);
      rx.close();
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1]);
      expect(done, isTrue);
    });

    test('a worker on a closed Rx can still be disposed', () {
      final rx = 0.obs;
      final worker = ever<int>(rx, (_) {});
      rx.close();
      expect(worker.dispose, returnsNormally);
    });

    testWidgets(
      'a worker reading inside its callback never subscribes an Obx',
      (
        t,
      ) async {
        final source = 0.obs;
        final mirrored = 0.obs;
        final label = 'x'.obs;
        ever<int>(source, (v) => mirrored.value = v);
        var builds = 0;
        await t.pumpWidget(
          Obx(() {
            builds++;
            source.value = 1; // write during build → worker runs synchronously
            return Text(label.value, textDirection: TextDirection.ltr);
          }),
        );
        mirrored.value = 99;
        await t.pump();
        await t.pump();
        expect(builds, 1);
      },
    );
  });

  group('rebuild scheduling', () {
    testWidgets('GetBuilder: update() during another build does not throw', (
      t,
    ) async {
      final c = Get.put(Ctrl());
      var builds = 0;
      var fired = false;
      await t.pumpWidget(
        Column(
          children: [
            GetBuilder<Ctrl>(
              builder: (_) {
                builds++;
                return const SizedBox();
              },
            ),
            DuringBuild(() {
              if (!fired) {
                fired = true;
                c.update();
              }
            }),
          ],
        ),
      );
      expect(t.takeException(), isNull);
      await t.pump();
      expect(builds, 2);
    });

    testWidgets('Obx: write during another build does not throw', (t) async {
      final rx = 0.obs;
      var builds = 0;
      var fired = false;
      await t.pumpWidget(
        Column(
          children: [
            Obx(() {
              builds++;
              return Text('${rx.value}', textDirection: TextDirection.ltr);
            }),
            DuringBuild(() {
              if (!fired) {
                fired = true;
                rx.value = 1;
              }
            }),
          ],
        ),
      );
      expect(t.takeException(), isNull);
      await t.pump();
      expect(builds, 2);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('outside a build, many writes cause one rebuild', (t) async {
      final rx = 0.obs;
      var builds = 0;
      await t.pumpWidget(
        Obx(() {
          builds++;
          return Text('${rx.value}', textDirection: TextDirection.ltr);
        }),
      );
      for (var i = 1; i <= 50; i++) {
        rx.value = i;
      }
      await t.pump();
      expect(builds, 2);
      expect(find.text('50'), findsOneWidget);
    });
  });

  group('closed GetxController', () {
    testWidgets('update() after close is a no-op', (t) async {
      final c = Get.put(Ctrl());
      await t.pumpWidget(GetBuilder<Ctrl>(builder: (_) => const SizedBox()));
      Get.delete<Ctrl>();
      expect(c.isClosed, isTrue);
      expect(c.update, returnsNormally);
      expect(() => c.update(['id']), returnsNormally);
      await t.pumpWidget(const SizedBox()); // unmounting is clean too
      expect(t.takeException(), isNull);
    });

    test('closing releases every listener', () {
      final c = Get.put(Ctrl())
        ..addListener(() {})
        ..addListenerId('x', () {});
      Get.delete<Ctrl>();
      expect(c.isDisposed, isTrue);
      expect(c.containsId('x'), isFalse);
    });
  });

  group('public refresh()', () {
    test('publishes an in-place mutation of a list element', () {
      final todos = [Todo()].obs;
      var calls = 0;
      todos.addListener(() => calls++);
      todos[0].done = true;
      todos.refresh();
      expect(calls, 1);
    });

    test('refresh after close is a no-op', () {
      final rx = 0.obs..close();
      expect(rx.refresh, returnsNormally);
    });
  });
}
