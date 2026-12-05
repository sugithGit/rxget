// Writing to reactive state while Flutter is building, laying out or tearing
// down the tree must never throw ("setState() or markNeedsBuild() called
// during build", "...when widget tree was locked") — for Obx, Obl and
// GetBuilder alike. The UI must still end up showing the latest value.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class _CounterState extends GetxState {
  final count = 0.obs;
  final items = <int>[].obs;

  @override
  void onClose() {
    count.close();
    items.close();
  }
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  int get count => state.count.value;
  set count(int v) => state.count.value = v;
}

class _OtherState extends GetxState {
  @override
  void onClose() {}
}

/// A controller whose lifecycle hooks write into [target], simulating a page
/// controller that pushes results into an app-level controller.
class SideEffectController extends GetxController<_OtherState> {
  SideEffectController(this.target, {this.onInitValue, this.onCloseValue});

  final CounterController target;
  final int? onInitValue;
  final int? onCloseValue;

  @override
  final state = _OtherState();

  @override
  void onInit() {
    super.onInit();
    if (onInitValue != null) {
      target
        ..count = onInitValue!
        ..update();
    }
  }

  @override
  void onClose() {
    if (onCloseValue != null) {
      target
        ..count = onCloseValue!
        ..update();
    }
    super.onClose();
  }
}

/// Runs [onBuild] from inside its own build method.
class DuringBuild extends StatelessWidget {
  const DuringBuild(this.onBuild, {super.key});
  final VoidCallback onBuild;

  @override
  Widget build(BuildContext context) {
    onBuild();
    return const SizedBox();
  }
}

/// Runs callbacks from initState / didChangeDependencies.
class LifecycleWriter extends StatefulWidget {
  const LifecycleWriter({this.onInitState, this.onDependencies, super.key});
  final VoidCallback? onInitState;
  final VoidCallback? onDependencies;

  @override
  State<LifecycleWriter> createState() => _LifecycleWriterState();
}

class _LifecycleWriterState extends State<LifecycleWriter> {
  @override
  void initState() {
    super.initState();
    widget.onInitState?.call();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.onDependencies?.call();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

Widget app(List<Widget> children) => MaterialApp(
  home: Scaffold(body: Column(children: children)),
);

/// Pumps until nothing is scheduled, without failing on endless animations.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump();
  }
}

void main() {
  tearDown(Get.resetInstance);

  group('Obx', () {
    testWidgets('a later sibling writes during build', (t) async {
      final rx = 0.obs;
      await t.pumpWidget(
        app([
          Obx(() => Text('v${rx.value}')),
          DuringBuild(() => rx.value = 1),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('v1'), findsOneWidget);
    });

    testWidgets('an earlier sibling writes during build', (t) async {
      final rx = 0.obs;
      await t.pumpWidget(
        app([
          DuringBuild(() => rx.value = 2),
          Obx(() => Text('v${rx.value}')),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('v2'), findsOneWidget);
    });

    testWidgets('a descendant writes the value its Obx reads', (t) async {
      final rx = 0.obs;
      await t.pumpWidget(
        app([
          Obx(
            () => Column(
              children: [
                Text('v${rx.value}'),
                DuringBuild(() => rx.value = 3),
              ],
            ),
          ),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('v3'), findsOneWidget);
    });

    testWidgets('Obx normalising its own value does not loop', (t) async {
      final rx = (-5).obs;
      var builds = 0;
      await t.pumpWidget(
        app([
          Obx(() {
            builds++;
            if (rx.value < 0) {
              rx.value = 0; // clamp while building
            }
            return Text('v${rx.value}');
          }),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('v0'), findsOneWidget);
      expect(builds, lessThanOrEqualTo(2));
    });

    testWidgets('initState writes', (t) async {
      final rx = 0.obs;
      await t.pumpWidget(
        app([
          Obx(() => Text('v${rx.value}')),
          LifecycleWriter(onInitState: () => rx.value = 4),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('v4'), findsOneWidget);
    });

    testWidgets('didChangeDependencies writes', (t) async {
      final rx = 0.obs;
      await t.pumpWidget(
        app([
          Obx(() => Text('v${rx.value}')),
          LifecycleWriter(onDependencies: () => rx.value = 5),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('v5'), findsOneWidget);
    });

    testWidgets('LayoutBuilder writes during layout', (t) async {
      final width = 0.0.obs;
      await t.pumpWidget(
        app([
          Obx(() => Text('w${width.value.round()}')),
          LayoutBuilder(
            builder: (context, constraints) {
              width.value = constraints.maxWidth;
              return const SizedBox();
            },
          ),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('w800'), findsOneWidget);
    });

    testWidgets('lazy ListView items write while being laid out', (t) async {
      final seen = 0.obs;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Obx(() => Text('seen${seen.value}')),
                Expanded(
                  child: ListView.builder(
                    itemCount: 100,
                    itemBuilder: (_, i) {
                      if (i > seen.value) {
                        seen.value = i;
                      }
                      return SizedBox(height: 50, child: Text('$i'));
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(seen.value, greaterThan(0));
      expect(find.text('seen${seen.value}'), findsOneWidget);

      await t.drag(find.byType(ListView), const Offset(0, -2000));
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('seen${seen.value}'), findsOneWidget);
    });

    testWidgets('RxList mutated during build', (t) async {
      final list = <int>[].obs;
      await t.pumpWidget(
        app([
          Obx(() => Text('n${list.length}')),
          DuringBuild(() {
            if (list.isEmpty) {
              list.addAll([1, 2, 3]);
            }
          }),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('n3'), findsOneWidget);
    });

    testWidgets('a worker fired by a write during build writes on', (t) async {
      final source = 0.obs;
      final derived = 0.obs;
      ever<int>(source, (v) => derived.value = v * 10);
      await t.pumpWidget(
        app([
          Obx(() => Text('d${derived.value}')),
          DuringBuild(() => source.value = 7),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('d70'), findsOneWidget);
    });

    testWidgets('many writes during one build cause one extra rebuild', (
      t,
    ) async {
      final rx = 0.obs;
      var builds = 0;
      await t.pumpWidget(
        app([
          Obx(() {
            builds++;
            return Text('v${rx.value}');
          }),
          DuringBuild(() {
            for (var i = 0; i < 100; i++) {
              rx.value = i;
            }
          }),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('v99'), findsOneWidget);
      expect(builds, 2);
    });
  });

  group('GetBuilder', () {
    testWidgets('another widget calls update() during build', (t) async {
      final c = Get.put(CounterController());
      var fired = false;
      await t.pumpWidget(
        app([
          GetBuilder<CounterController>(builder: (c) => Text('c${c.count}')),
          DuringBuild(() {
            if (!fired) {
              fired = true;
              c
                ..count = 1
                ..update();
            }
          }),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('c1'), findsOneWidget);
    });

    testWidgets('update([id]) during build', (t) async {
      final c = Get.put(CounterController());
      var fired = false;
      await t.pumpWidget(
        app([
          GetBuilder<CounterController>(
            id: 'counter',
            builder: (c) => Text('c${c.count}'),
          ),
          DuringBuild(() {
            if (!fired) {
              fired = true;
              c
                ..count = 2
                ..update(['counter']);
            }
          }),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('c2'), findsOneWidget);
    });

    testWidgets('a builder updating a different controller', (t) async {
      Get.put(CounterController(), tag: 'a');
      final b = Get.put(CounterController(), tag: 'b');
      await t.pumpWidget(
        app([
          GetBuilder<CounterController>(
            tag: 'b',
            builder: (b) => Text('b${b.count}'),
          ),
          GetBuilder<CounterController>(
            tag: 'a',
            builder: (a) {
              if (b.count != a.count + 1) {
                b
                  ..count = a.count + 1
                  ..update();
              }
              return Text('a${a.count}');
            },
          ),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('b1'), findsOneWidget);
    });

    testWidgets('GetBuilder(init:) whose onInit updates a live controller', (
      t,
    ) async {
      final shared = Get.put(CounterController());
      await t.pumpWidget(
        app([
          GetBuilder<CounterController>(builder: (c) => Text('c${c.count}')),
          Obx(() => Text('o${shared.state.count.value}')),
          GetBuilder<SideEffectController>(
            init: SideEffectController(shared, onInitValue: 9),
            builder: (_) => const SizedBox(),
          ),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('c9'), findsOneWidget);
      expect(find.text('o9'), findsOneWidget);
    });
  });

  group('GetInWidget lifecycle side effects', () {
    testWidgets('eager controller onInit writes state shown above it', (
      t,
    ) async {
      final shared = Get.put(CounterController());
      await t.pumpWidget(
        app([
          Obx(() => Text('o${shared.state.count.value}')),
          GetBuilder<CounterController>(builder: (c) => Text('c${c.count}')),
          GetInWidget(
            dependencies: [
              GetIn<SideEffectController>(
                () => SideEffectController(shared, onInitValue: 11),
                lazy: false,
              ),
            ],
            child: const SizedBox(),
          ),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('o11'), findsOneWidget);
      expect(find.text('c11'), findsOneWidget);
    });

    testWidgets('onClose during unmount writes state shown elsewhere', (
      t,
    ) async {
      final shared = Get.put(CounterController());
      final show = true.obs;
      await t.pumpWidget(
        app([
          Obx(() => Text('o${shared.state.count.value}')),
          GetBuilder<CounterController>(builder: (c) => Text('c${c.count}')),
          Obx(
            () => show.value
                ? GetInWidget(
                    dependencies: [
                      GetIn<SideEffectController>(
                        () => SideEffectController(shared, onCloseValue: 12),
                        lazy: false,
                      ),
                    ],
                    child: const SizedBox(),
                  )
                : const SizedBox(),
          ),
        ]),
      );
      show.value = false; // unmount → GetInWidget.dispose → onClose → writes
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('o12'), findsOneWidget);
      expect(find.text('c12'), findsOneWidget);
    });

    testWidgets('onClose when a route is popped writes state on the page '
        'below', (t) async {
      final shared = Get.put(CounterController());
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  Obx(() => Text('o${shared.state.count.value}')),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GetInWidget(
                          dependencies: [
                            GetIn<SideEffectController>(
                              () => SideEffectController(
                                shared,
                                onInitValue: 20,
                                onCloseValue: 21,
                              ),
                              lazy: false,
                            ),
                          ],
                          child: const Scaffold(body: Text('details')),
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(shared.count, 20);

      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('o21'), findsOneWidget);
    });
  });

  group('Obl', () {
    testWidgets('effect writes state read by an Obx', (t) async {
      final step = 0.obs;
      final label = ''.obs;
      await t.pumpWidget(
        app([
          Obx(() => Text('l${label.value}')),
          Obl(() {
            label.value = 'step${step.value}';
          }, child: const SizedBox()),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(find.text('lstep0'), findsOneWidget);

      step.value = 1;
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('lstep1'), findsOneWidget);
    });

    testWidgets('a write during build re-runs the effect', (t) async {
      final rx = 0.obs;
      final seen = <int>[];
      await t.pumpWidget(
        app([
          Obl(() => seen.add(rx.value), child: const SizedBox()),
          DuringBuild(() => rx.value = 1),
        ]),
      );
      expect(t.takeException(), isNull);
      await settle(t);
      expect(seen.last, 1);
    });
  });

  testWidgets('first build of runApp (outside a frame) can write', (t) async {
    final rx = 0.obs;
    runApp(
      app([
        Obx(() => Text('v${rx.value}')),
        DuringBuild(() => rx.value = 30),
      ]),
    );
    await settle(t);
    expect(t.takeException(), isNull);
    expect(find.text('v30'), findsOneWidget);
  });

  testWidgets('writes from microtasks, timers and post-frame callbacks', (
    t,
  ) async {
    final rx = 0.obs;
    await t.pumpWidget(app([Obx(() => Text('v${rx.value}'))]));
    await Future.microtask(() => rx.value = 1);
    await settle(t);
    expect(find.text('v1'), findsOneWidget);

    WidgetsBinding.instance
      ..addPostFrameCallback((_) => rx.value = 2)
      // A post-frame callback only runs when a frame is scheduled.
      ..scheduleFrame();
    await settle(t);
    expect(find.text('v2'), findsOneWidget);

    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 10),
        () => rx.value = 3,
      ),
    );
    await t.pump(const Duration(milliseconds: 20));
    await settle(t);
    expect(find.text('v3'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
