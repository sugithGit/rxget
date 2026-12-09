// Backward-compatibility suite for the widget layer: Obx, Obl, GetBuilder,
// GetInWidget and the controller lifecycle, used the way 1.0.0 apps use them.
// Must pass on the 1.0.0 implementation and on the current one.
//
// One write per line keeps the sequence of notifications easy to follow.
// ignore_for_file: cascade_invocations

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class _CounterState extends GetxState {
  final _count = 0.obs;
  final _name = 'a'.obs;
  int get count => _count.value;
  String get name => _name.value;

  @override
  void onClose() {
    _count.close();
    _name.close();
  }
}

class CounterController extends GetxController<_CounterState> {
  CounterController([this.label = '']) {
    created++;
  }
  static int created = 0;
  final String label;
  final events = <String>[];

  @override
  final state = _CounterState();

  @override
  void onInit() {
    super.onInit();
    events.add('init');
  }

  @override
  void onReady() {
    super.onReady();
    events.add('ready');
  }

  @override
  void onClose() {
    events.add('close');
    super.onClose();
  }

  void increment() {
    state._count.value++;
    update();
  }

  void incrementSilently() => state._count.value++;

  void rename(String v) {
    state._name.value = v;
    update(['name']);
  }
}

class _UserState extends GetxState {
  final _name = 'john'.obs;
  String get name => _name.value;

  @override
  void onClose() => _name.close();
}

class UserController extends GetxController<_UserState> {
  @override
  final state = _UserState();

  void rename(String v) => state._name.value = v;
}

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  setUp(() => CounterController.created = 0);
  tearDown(Get.resetInstance);

  group('Obx', () {
    testWidgets('rebuilds when a read variable changes', (t) async {
      final count = 0.obs;
      await t.pumpWidget(wrap(Obx(() => Text('c${count.value}'))));
      expect(find.text('c0'), findsOneWidget);
      count.value++;
      await t.pump();
      expect(find.text('c1'), findsOneWidget);
    });

    testWidgets('does not rebuild for unrelated variables', (t) async {
      final a = 0.obs;
      final b = 0.obs;
      var builds = 0;
      await t.pumpWidget(
        wrap(
          Obx(() {
            builds++;
            return Text('a${a.value}');
          }),
        ),
      );
      b.value = 5;
      await t.pump();
      expect(builds, 1);
    });

    testWidgets('follows conditional reads', (t) async {
      final flag = true.obs;
      final a = 'A'.obs;
      final b = 'B'.obs;
      var builds = 0;
      await t.pumpWidget(
        wrap(
          Obx(() {
            builds++;
            return Text(flag.value ? a.value : b.value);
          }),
        ),
      );
      flag.value = false;
      await t.pump();
      expect(find.text('B'), findsOneWidget);
      final afterSwitch = builds;
      a.value = 'A2'; // no longer read
      await t.pump();
      expect(builds, afterSwitch);
      b.value = 'B2';
      await t.pump();
      expect(find.text('B2'), findsOneWidget);
    });

    testWidgets('nested Obx rebuild independently', (t) async {
      final outer = 0.obs;
      final inner = 0.obs;
      var outerBuilds = 0;
      var innerBuilds = 0;
      await t.pumpWidget(
        wrap(
          Obx(() {
            outerBuilds++;
            return Column(
              children: [
                Text('o${outer.value}'),
                Obx(() {
                  innerBuilds++;
                  return Text('i${inner.value}');
                }),
              ],
            );
          }),
        ),
      );
      inner.value = 1;
      await t.pump();
      expect(outerBuilds, 1);
      expect(innerBuilds, 2);
      expect(find.text('i1'), findsOneWidget);
    });

    testWidgets('works with RxList, RxMap and controller state', (t) async {
      final c = Get.put(CounterController());
      final list = <String>[].obs;
      final map = <String, int>{}.obs;
      await t.pumpWidget(
        wrap(
          Column(
            children: [
              Obx(() => Text('n${list.length}')),
              Obx(() => Text('m${map['k'] ?? 0}')),
              Obx(() => Text('c${c.state.count}')),
            ],
          ),
        ),
      );
      list.add('x');
      map['k'] = 4;
      c.incrementSilently();
      await t.pump();
      expect(find.text('n1'), findsOneWidget);
      expect(find.text('m4'), findsOneWidget);
      expect(find.text('c1'), findsOneWidget);
    });

    testWidgets('a second controller state works in Obx', (t) async {
      final u = Get.put(UserController());
      await t.pumpWidget(wrap(Obx(() => Text(u.state.name))));
      u.rename('jane');
      await t.pump();
      expect(find.text('jane'), findsOneWidget);
    });

    testWidgets('an Obx that reads nothing reports ObxError', (t) async {
      await t.pumpWidget(wrap(Obx(() => const Text('static'))));
      expect(t.takeException(), isA<ObxError>());
    });

    testWidgets('unmounting stops rebuilds and keeps the variable usable', (
      t,
    ) async {
      final count = 0.obs;
      await t.pumpWidget(wrap(Obx(() => Text('c${count.value}'))));
      await t.pumpWidget(wrap(const SizedBox()));
      count.value = 3;
      await t.pump();
      expect(count.value, 3);
      expect(t.takeException(), isNull);
    });
  });

  group('Obl', () {
    testWidgets('runs the effect on build and on change, child is static', (
      t,
    ) async {
      final step = 0.obs;
      final seen = <int>[];
      var childBuilds = 0;
      await t.pumpWidget(
        wrap(
          Obl(
            () => seen.add(step.value),
            child: Builder(
              builder: (_) {
                childBuilds++;
                return const Text('child');
              },
            ),
          ),
        ),
      );
      step.value = 1;
      await t.pump();
      step.value = 2;
      await t.pump();
      expect(seen, [0, 1, 2]);
      expect(childBuilds, 1);
    });
  });

  group('GetBuilder', () {
    testWidgets('init: creates, registers and removes the controller', (
      t,
    ) async {
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            init: CounterController(),
            builder: (c) => Text('c${c.state.count}'),
          ),
        ),
      );
      final c = Get.find<CounterController>();
      c.increment();
      await t.pump();
      expect(find.text('c1'), findsOneWidget);

      await t.pumpWidget(wrap(const SizedBox()));
      expect(Get.isRegistered<CounterController>(), isFalse);
      expect(c.events, contains('close'));
    });

    testWidgets('autoRemove: false keeps the controller', (t) async {
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            init: CounterController(),
            autoRemove: false,
            builder: (c) => const SizedBox(),
          ),
        ),
      );
      await t.pumpWidget(wrap(const SizedBox()));
      expect(Get.isRegistered<CounterController>(), isTrue);
    });

    testWidgets('a controller registered elsewhere is used, not removed', (
      t,
    ) async {
      final c = Get.put(CounterController());
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            builder: (c) => Text('c${c.state.count}'),
          ),
        ),
      );
      c.increment();
      await t.pump();
      expect(find.text('c1'), findsOneWidget);
      await t.pumpWidget(wrap(const SizedBox()));
      expect(Get.find<CounterController>(), same(c));
    });

    testWidgets('global: false keeps the controller local', (t) async {
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            init: CounterController(),
            global: false,
            builder: (c) => Text('c${c.state.count}'),
          ),
        ),
      );
      expect(Get.isRegistered<CounterController>(), isFalse);
      expect(find.text('c0'), findsOneWidget);
    });

    testWidgets('id: only that group rebuilds', (t) async {
      final c = Get.put(CounterController());
      var nameBuilds = 0;
      var allBuilds = 0;
      await t.pumpWidget(
        wrap(
          Column(
            children: [
              GetBuilder<CounterController>(
                id: 'name',
                builder: (c) {
                  nameBuilds++;
                  return Text(c.state.name);
                },
              ),
              GetBuilder<CounterController>(
                builder: (c) {
                  allBuilds++;
                  return Text('c${c.state.count}');
                },
              ),
            ],
          ),
        ),
      );
      c.rename('b');
      await t.pump();
      expect(find.text('b'), findsOneWidget);
      expect(nameBuilds, 2);
      expect(allBuilds, 1);

      c.increment();
      await t.pump();
      expect(nameBuilds, 2);
      expect(allBuilds, 2);
    });

    testWidgets('filter: rebuilds only when the filtered value changes', (
      t,
    ) async {
      final c = Get.put(CounterController());
      var builds = 0;
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            filter: (c) => c.state.count.isEven,
            builder: (c) {
              builds++;
              return Text('c${c.state.count}');
            },
          ),
        ),
      );
      c.increment(); // 1: odd → rebuild
      await t.pump();
      c.rename('z'); // count unchanged → no rebuild
      c.update();
      await t.pump();
      expect(builds, 2);
    });

    testWidgets('tag: resolves the tagged controller', (t) async {
      Get.put(CounterController('a'), tag: 'a');
      final b = Get.put(CounterController('b'), tag: 'b');
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            tag: 'b',
            builder: (c) => Text('${c.label}${c.state.count}'),
          ),
        ),
      );
      b.increment();
      await t.pump();
      expect(find.text('b1'), findsOneWidget);
    });

    testWidgets('update(condition: false) and update([]) do nothing', (
      t,
    ) async {
      final c = Get.put(CounterController());
      var builds = 0;
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            builder: (_) {
              builds++;
              return const SizedBox();
            },
          ),
        ),
      );
      c.update(null, false);
      c.update([]);
      await t.pump();
      expect(builds, 1);
    });

    testWidgets('initState and dispose callbacks run', (t) async {
      final calls = <String>[];
      await t.pumpWidget(
        wrap(
          GetBuilder<CounterController>(
            init: CounterController(),
            initState: (_) => calls.add('init'),
            dispose: (_) => calls.add('dispose'),
            builder: (_) => const SizedBox(),
          ),
        ),
      );
      await t.pumpWidget(wrap(const SizedBox()));
      expect(calls, ['init', 'dispose']);
    });
  });

  group('GetInWidget', () {
    testWidgets('lazy dependency is created on first find', (t) async {
      await t.pumpWidget(
        wrap(
          GetInWidget(
            dependencies: [GetIn<CounterController>(CounterController.new)],
            child: const SizedBox(),
          ),
        ),
      );
      expect(Get.isRegistered<CounterController>(), isTrue);
      expect(CounterController.created, 0);
      Get.find<CounterController>();
      expect(CounterController.created, 1);
    });

    testWidgets('eager dependency, used by GetBuilder and Obx, removed with '
        'the widget', (t) async {
      await t.pumpWidget(
        wrap(
          GetInWidget(
            dependencies: [
              GetIn<CounterController>(CounterController.new, lazy: false),
            ],
            child: Column(
              children: [
                GetBuilder<CounterController>(
                  builder: (c) => Text('b${c.state.count}'),
                ),
                Builder(
                  builder: (_) {
                    final c = Get.find<CounterController>();
                    return Obx(() => Text('o${c.state.count}'));
                  },
                ),
              ],
            ),
          ),
        ),
      );
      final c = Get.find<CounterController>();
      c.increment();
      await t.pump();
      expect(find.text('b1'), findsOneWidget);
      expect(find.text('o1'), findsOneWidget);

      await t.pumpWidget(wrap(const SizedBox()));
      expect(Get.isRegistered<CounterController>(), isFalse);
      expect(c.events.last, 'close');
    });

    testWidgets('tagged and dependent bindings', (t) async {
      await t.pumpWidget(
        wrap(
          GetInWidget(
            dependencies: [
              GetIn<CounterController>(
                () => CounterController('x'),
                tag: 'x',
              ),
              GetIn<UserController>(UserController.new),
            ],
            child: const SizedBox(),
          ),
        ),
      );
      expect(Get.find<CounterController>(tag: 'x').label, 'x');
      expect(Get.find<UserController>().state.name, 'john');
      await t.pumpWidget(wrap(const SizedBox()));
      expect(Get.isRegistered<CounterController>(tag: 'x'), isFalse);
      expect(Get.isRegistered<UserController>(), isFalse);
    });
  });

  testWidgets('lifecycle order: init → ready → close', (t) async {
    await t.pumpWidget(
      wrap(
        GetBuilder<CounterController>(
          init: CounterController(),
          builder: (_) => const SizedBox(),
        ),
      ),
    );
    final c = Get.find<CounterController>();
    await t.pump();
    await t.pumpWidget(wrap(const SizedBox()));
    expect(c.events, ['init', 'ready', 'close']);
  });
}
