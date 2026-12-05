import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

/// Uses the controller so a lazy binding is actually created.
class Reader extends StatelessWidget {
  const Reader({super.key});

  @override
  Widget build(BuildContext context) {
    Get.find<Ctrl>();
    return const SizedBox();
  }
}

/// Hosts up to two GetInWidgets whose presence and layout can be toggled.
class Host extends StatefulWidget {
  const Host({
    required this.a,
    required this.b,
    this.nested = false,
    super.key,
  });

  final GetInBase a;
  final GetInBase b;
  final bool nested;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  bool showA = true;
  bool showB = true;
  int rebuilds = 0;

  void toggle({bool? a, bool? b}) => setState(() {
    showA = a ?? showA;
    showB = b ?? showB;
  });

  void rebuild() => setState(() => rebuilds++);

  @override
  Widget build(BuildContext context) {
    final inner = showB
        ? GetInWidget(
            key: const ValueKey('b'),
            dependencies: [widget.b],
            child: const Reader(),
          )
        : const SizedBox();
    if (widget.nested) {
      return showA
          ? GetInWidget(
              dependencies: [widget.a],
              child: Column(children: [const Reader(), inner]),
            )
          : const SizedBox();
    }
    return Column(
      children: [
        if (showA)
          GetInWidget(
            key: const ValueKey('a'),
            dependencies: [widget.a],
            child: const Reader(),
          ),
        inner,
      ],
    );
  }
}

void main() {
  setUp(() => Ctrl.created = 0);
  tearDown(Get.resetInstance);

  HostState host(WidgetTester t) => t.state<HostState>(find.byType(Host));

  // Every scenario runs with one reused GetIn object and with two separate
  // GetIn objects for the same type: both must behave identically.
  final variants = <String, (GetInBase, GetInBase) Function()>{
    'same GetIn object': () {
      final shared = GetIn<Ctrl>(Ctrl.new);
      return (shared, shared);
    },
    'separate GetIn objects': () =>
        (GetIn<Ctrl>(Ctrl.new), GetIn<Ctrl>(Ctrl.new)),
  };

  for (final MapEntry(key: name, value: make) in variants.entries) {
    group(name, () {
      for (final nested in [false, true]) {
        final layout = nested ? 'nested' : 'siblings';

        testWidgets('$layout: one instance shared by both widgets', (t) async {
          final (a, b) = make();
          await t.pumpWidget(Host(a: a, b: b, nested: nested));
          expect(Ctrl.created, 1);
        });

        testWidgets('$layout: removing the second keeps the original', (
          t,
        ) async {
          final (a, b) = make();
          await t.pumpWidget(Host(a: a, b: b, nested: nested));
          final original = Get.find<Ctrl>();

          host(t).toggle(b: false);
          await t.pump();
          expect(Get.find<Ctrl>(), same(original));
          expect(original.closes, 0);

          host(t).toggle(a: false);
          await t.pump();
          expect(Get.isRegistered<Ctrl>(), isFalse);
          expect(original.closes, 1);
        });

        if (!nested) {
          // Nested: removing the outer widget removes the inner one too.
          testWidgets('$layout: removing the original first keeps it for '
              'the second', (t) async {
            final (a, b) = make();
            await t.pumpWidget(Host(a: a, b: b));
            final original = Get.find<Ctrl>();

            host(t).toggle(a: false);
            await t.pump();
            expect(Get.find<Ctrl>(), same(original));
            expect(original.isClosed, isFalse);

            host(t).toggle(b: false);
            await t.pump();
            expect(Get.isRegistered<Ctrl>(), isFalse);
            expect(original.closes, 1);
          });
        }

        testWidgets('$layout: removing the outer/whole tree disposes once', (
          t,
        ) async {
          final (a, b) = make();
          await t.pumpWidget(Host(a: a, b: b, nested: nested));
          final original = Get.find<Ctrl>();

          await t.pumpWidget(const SizedBox());
          expect(Get.isRegistered<Ctrl>(), isFalse);
          expect(original.closes, 1);
        });

        testWidgets('$layout: parent rebuilds neither re-register nor leak', (
          t,
        ) async {
          final (a, b) = make();
          await t.pumpWidget(Host(a: a, b: b, nested: nested));
          final original = Get.find<Ctrl>();
          for (var i = 0; i < 5; i++) {
            host(t).rebuild();
            await t.pump();
          }
          // Rebuild the Host itself with brand-new GetIn objects too.
          final (a2, b2) = make();
          await t.pumpWidget(Host(a: a2, b: b2, nested: nested));
          expect(Get.find<Ctrl>(), same(original));
          expect(Ctrl.created, 1);

          host(t).toggle(b: false);
          await t.pump();
          expect(original.closes, 0);
          await t.pumpWidget(const SizedBox());
          expect(Get.isRegistered<Ctrl>(), isFalse);
          expect(original.closes, 1);
        });

        testWidgets('$layout: re-adding after full removal creates a new '
            'instance', (t) async {
          final (a, b) = make();
          await t.pumpWidget(Host(a: a, b: b, nested: nested));
          final first = Get.find<Ctrl>();
          await t.pumpWidget(const SizedBox());

          await t.pumpWidget(Host(a: a, b: b, nested: nested));
          final second = Get.find<Ctrl>();
          expect(second, isNot(same(first)));
          expect(first.closes, 1);
          expect(second.isClosed, isFalse);
        });
      }
    });
  }

  testWidgets('a Get.put instance survives scoped widgets coming and going', (
    t,
  ) async {
    final global = Get.put(Ctrl());
    final shared = GetIn<Ctrl>(Ctrl.new);
    await t.pumpWidget(Host(a: shared, b: shared));
    expect(Get.find<Ctrl>(), same(global));
    await t.pumpWidget(const SizedBox());
    expect(Get.find<Ctrl>(), same(global));
    expect(global.closes, 0);
  });

  testWidgets('moving a GetInWidget with a GlobalKey does not dispose it', (
    t,
  ) async {
    final key = GlobalKey();
    final binding = GetIn<Ctrl>(Ctrl.new);
    Widget scoped() => GetInWidget(
      key: key,
      dependencies: [binding],
      child: const Reader(),
    );
    await t.pumpWidget(Column(children: [scoped()]));
    final original = Get.find<Ctrl>();
    await t.pumpWidget(
      Row(textDirection: TextDirection.ltr, children: [scoped()]),
    );
    expect(Get.find<Ctrl>(), same(original));
    expect(original.closes, 0);
    expect(Ctrl.created, 1);
  });
}
