import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_rxget/hooks_rxget.dart';
import 'package:rxget/rxget.dart';

class Ctrl with GetLifeCycleMixin {
  Ctrl() {
    created++;
  }
  static int created = 0;
  int closes = 0;

  @override
  void onClose() => closes++;
}

class _CounterState extends GetxState {
  final count = 0.obs;
  @override
  void onClose() => count.close();
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();
}

/// Two hook widgets side by side, each removable.
class Pair extends StatefulWidget {
  const Pair({required this.first, required this.second, super.key});
  final GetIn<Ctrl> first;
  final GetIn<Ctrl> second;

  @override
  State<Pair> createState() => PairState();
}

class PairState extends State<Pair> {
  bool showFirst = true;
  bool showSecond = true;

  void set({bool? first, bool? second}) => setState(() {
    showFirst = first ?? showFirst;
    showSecond = second ?? showSecond;
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (showFirst) _User(widget.first, key: const ValueKey(1)),
        if (showSecond) _User(widget.second, key: const ValueKey(2)),
      ],
    );
  }
}

class _User extends HookWidget {
  const _User(this.binding, {super.key});
  final GetIn<Ctrl> binding;

  @override
  Widget build(BuildContext context) {
    useGetIn(binding);
    return const SizedBox();
  }
}

Widget app(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

void main() {
  setUp(() => Ctrl.created = 0);
  tearDown(Get.resetInstance);

  PairState pair(WidgetTester t) => t.state<PairState>(find.byType(Pair));

  final variants = <String, (GetIn<Ctrl>, GetIn<Ctrl>) Function()>{
    'same GetIn object': () {
      final shared = GetIn<Ctrl>(Ctrl.new);
      return (shared, shared);
    },
    'separate GetIn objects': () =>
        (GetIn<Ctrl>(Ctrl.new), GetIn<Ctrl>(Ctrl.new)),
  };

  for (final MapEntry(key: name, value: make) in variants.entries) {
    group(name, () {
      testWidgets('two hooks share one instance', (t) async {
        final (a, b) = make();
        await t.pumpWidget(app(Pair(first: a, second: b)));
        expect(Ctrl.created, 1);
      });

      testWidgets('removing the second keeps the original', (t) async {
        final (a, b) = make();
        await t.pumpWidget(app(Pair(first: a, second: b)));
        final c = Get.find<Ctrl>();
        pair(t).set(second: false);
        await t.pump();
        expect(Get.find<Ctrl>(), same(c));
        expect(c.closes, 0);
        pair(t).set(first: false);
        await t.pump();
        expect(Get.isRegistered<Ctrl>(), isFalse);
        expect(c.closes, 1);
      });

      testWidgets('removing the original first keeps it for the second', (
        t,
      ) async {
        final (a, b) = make();
        await t.pumpWidget(app(Pair(first: a, second: b)));
        final c = Get.find<Ctrl>();
        pair(t).set(first: false);
        await t.pump();
        expect(Get.find<Ctrl>(), same(c));
        expect(c.isClosed, isFalse);
        pair(t).set(second: false);
        await t.pump();
        expect(Get.isRegistered<Ctrl>(), isFalse);
        expect(c.closes, 1);
      });
    });
  }

  testWidgets('a Get.put instance is used but never deleted by the hook', (
    t,
  ) async {
    final global = Get.put(Ctrl());
    await t.pumpWidget(
      app(Pair(first: GetIn<Ctrl>(Ctrl.new), second: GetIn<Ctrl>(Ctrl.new))),
    );
    expect(Get.find<Ctrl>(), same(global));
    await t.pumpWidget(app(const SizedBox()));
    expect(Get.find<Ctrl>(), same(global));
    expect(global.closes, 0);
  });

  testWidgets('hook rebuilds keep the same instance', (t) async {
    final rebuild = 0.obs;
    final binding = GetIn<Ctrl>(Ctrl.new);
    Ctrl? last;
    await t.pumpWidget(
      app(
        HookBuilder(
          builder: (_) {
            last = useGetIn(binding);
            return Obx(() => Text('${rebuild.value}'));
          },
        ),
      ),
    );
    final first = last;
    for (var i = 0; i < 3; i++) {
      rebuild.value++;
      await t.pump();
    }
    expect(last, same(first));
    expect(Ctrl.created, 1);
  });

  testWidgets('a controller from useGetIn drives Obx and GetBuilder', (
    t,
  ) async {
    late CounterController c;
    await t.pumpWidget(
      app(
        HookBuilder(
          builder: (_) {
            c = useGetIn(GetIn<CounterController>(CounterController.new));
            return Column(
              children: [
                Obx(() => Text('o${c.state.count.value}')),
                GetBuilder<CounterController>(
                  builder: (c) => Text('b${c.state.count.value}'),
                ),
              ],
            );
          },
        ),
      ),
    );
    c.state.count.value = 2;
    c.update();
    await t.pump();
    expect(find.text('o2'), findsOneWidget);
    expect(find.text('b2'), findsOneWidget);

    await t.pumpWidget(app(const SizedBox()));
    expect(Get.isRegistered<CounterController>(), isFalse);
  });
}
