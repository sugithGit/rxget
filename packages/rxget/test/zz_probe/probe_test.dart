import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';
import 'counter_controller.dart';

class FakeCounterRepository implements CounterRepository {
  FakeCounterRepository({this.initial = 0, this.fail = false});
  final int initial;
  final bool fail;
  final saved = <int>[];
  @override
  Future<int> load() async {
    if (fail) throw StateError('offline');
    return initial;
  }

  @override
  Future<void> save(int value) async => saved.add(value);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() {
    Get.deleteAll(force: true);
    Get.reset();
  });

  test('increment', () {
    final c = Get.put(CounterController(FakeCounterRepository()));
    c.increment();
    c.increment();
    expect(c.state.count, 2);
  });
  test('load success', () async {
    final c = Get.put(CounterController(FakeCounterRepository(initial: 42)));
    final p = c.load();
    expect(c.state.loading, isTrue);
    await p;
    expect(c.state.loading, isFalse);
    expect(c.state.count, 42);
    expect(c.state.error, isNull);
  });
  test('load failure', () async {
    final c = Get.put(CounterController(FakeCounterRepository(fail: true)));
    await c.load();
    expect(c.state.error, contains('offline'));
  });
  test('standalone', () {
    final c = CounterController(FakeCounterRepository())..onStart();
    c.increment();
    expect(c.state.count, 1);
    c.onDelete();
    expect(c.isClosed, isTrue);
  });
  test('onClose', () {
    final c = Get.put(CounterController(FakeCounterRepository()));
    expect(c.initialized, isTrue);
    Get.delete<CounterController>();
    expect(c.isClosed, isTrue);
    expect(Get.isRegistered<CounterController>(), isFalse);
  });
  test('RxList', () async {
    final items = <String>[].obs;
    var n = 0;
    final sub = items.listen((_) => n++);
    items.add('a');
    items.addAll(['b', 'c']);
    await Future<void>.delayed(Duration.zero);
    expect(n, 2);
    expect(items, ['a', 'b', 'c']);
    await sub.cancel();
    items.close();
  });
  test('same value', () async {
    final n = 1.obs;
    var calls = 0;
    n.listen((_) => calls++);
    n.value = 1;
    n.value = 2;
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    n.close();
  });
  test('ever', () async {
    final count = 0.obs;
    final seen = <int>[];
    final w = ever<int>(count, seen.add);
    count.value = 1;
    expect(seen, isEmpty);
    await Future<void>.delayed(Duration.zero);
    expect(seen, [1]);
    w.dispose();
    count.value = 2;
    await Future<void>.delayed(Duration.zero);
    expect(seen, [1]);
    count.close();
  });
  test('debounce fakeAsync', () {
    fakeAsync((async) {
      final repo = FakeCounterRepository();
      final c = Get.put(CounterController(repo));
      c.increment();
      c.increment();
      c.increment();
      async.elapse(const Duration(milliseconds: 499));
      expect(repo.saved, isEmpty);
      async.elapse(const Duration(milliseconds: 1));
      expect(repo.saved, [3]);
      Get.delete<CounterController>();
    });
  });
  test('put does not overwrite; replace does', () {
    Get.put<CounterRepository>(FakeCounterRepository(initial: 1));
    Get.put<CounterRepository>(FakeCounterRepository(initial: 2));
    expect((Get.find<CounterRepository>() as FakeCounterRepository).initial, 1);
    Get.replace<CounterRepository>(FakeCounterRepository(initial: 3));
    expect((Get.find<CounterRepository>() as FakeCounterRepository).initial, 3);
  });
  testWidgets('obx', (tester) async {
    final c = Get.put(CounterController(FakeCounterRepository()));
    await tester.pumpWidget(
      MaterialApp(home: Obx(() => Text('count: ${c.state.count}'))),
    );
    expect(find.text('count: 0'), findsOneWidget);
    c.increment();
    await tester.pump();
    expect(find.text('count: 1'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
  });
  testWidgets('getbuilder', (tester) async {
    Get.put(CounterController(FakeCounterRepository()));
    await tester.pumpWidget(
      MaterialApp(
        home: GetBuilder<CounterController>(
          builder: (c) => Text(c.state.editing ? 'editing' : 'viewing'),
        ),
      ),
    );
    expect(find.text('viewing'), findsOneWidget);
    Get.find<CounterController>().toggleEditing();
    await tester.pump();
    expect(find.text('editing'), findsOneWidget);
  });
  testWidgets('getin scope', (tester) async {
    Get.put<CounterRepository>(FakeCounterRepository(initial: 5));
    late CounterController c;
    await tester.pumpWidget(
      MaterialApp(
        home: GetInWidget(
          dependencies: [
            GetIn<CounterController>(
              () => CounterController(Get.find<CounterRepository>()),
            ),
          ],
          child: Builder(
            builder: (_) {
              c = Get.find<CounterController>();
              return Obx(() => Text('${c.state.count}'));
            },
          ),
        ),
      ),
    );
    expect(Get.isRegistered<CounterController>(), isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(Get.isRegistered<CounterController>(), isFalse);
    expect(c.isClosed, isTrue);
  });
  testWidgets('debounce in testWidgets', (tester) async {
    final repo = FakeCounterRepository();
    final c = Get.put(CounterController(repo));
    c.increment();
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.saved, [1]);
    Get.delete<CounterController>();
  });
  testWidgets('obl snackbar', (tester) async {
    final c = Get.put(CounterController(FakeCounterRepository(fail: true)));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Obl(() {
              final error = c.state.error;
              if (error != null) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(error)));
              }
            }, child: const SizedBox()),
          ),
        ),
      ),
    );
    await c.load();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    expect(find.textContaining('offline'), findsOneWidget);
  });
  testWidgets('obx on closed rx throws', (tester) async {
    final x = 0.obs..close();
    await tester.pumpWidget(MaterialApp(home: Obx(() => Text('${x.value}'))));
    print('closed obx exception: ${tester.takeException().runtimeType}');
  });

  test('reset now closes', () {
    final c = Get.put(CounterController(FakeCounterRepository()), permanent: true);
    Get.reset();
    print('reset closes: ${c.isClosed} registered=${Get.isRegistered<CounterController>()}');
  });
  testWidgets('getin parent rebuild no leak', (tester) async {
    final flip = false.obs;
    await tester.pumpWidget(MaterialApp(home: Obx(() => GetInWidget(
      dependencies: [GetIn<CounterController>(() => CounterController(FakeCounterRepository()), lazy: false)],
      child: Text('${flip.value}'),
    ))));
    flip.value = true;
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    print('after parent rebuild+unmount registered=${Get.isRegistered<CounterController>()}');
    flip.close();
  });
  testWidgets('getbuilder lazy getin autoRemove', (tester) async {
    final show = true.obs;
    await tester.pumpWidget(MaterialApp(home: GetInWidget(
      dependencies: [GetIn<CounterController>(() => CounterController(FakeCounterRepository()))],
      child: Obx(() => show.value ? GetBuilder<CounterController>(builder: (c) => Text('x')) : const SizedBox()),
    )));
    show.value = false;
    await tester.pump();
    print('lazy getin after GetBuilder unmount registered=${Get.isRegistered<CounterController>()}');
    show.close();
  });
  test('RxList() empty add', () {
    final l = RxList<int>();
    try { l.add(1); print('RxList() add ok'); } catch (e) { print('RxList() add throws ${e.runtimeType}'); }
  });
  test('listen after worker dispose', () async {
    final x = 0.obs;
    final w = ever<int>(x, (_) {});
    w.dispose();
    var got = -1;
    ever<int>(x, (v) => got = v);
    x.value = 3;
    await Future<void>.delayed(Duration.zero);
    print('ever after dispose got=$got');
  });
}
