# Testing

rxget's shape makes controllers easy to test: state is read through plain
getters, every change goes through a controller method, and dependencies come
from one container you can fill with fakes. This guide covers everything from a
one-line unit test to widget tests with fake time.

- [Setup](#setup)
- [Test isolation: setUp and tearDown](#test-isolation-setup-and-teardown)
- [What a test can and cannot touch](#what-a-test-can-and-cannot-touch)
- [Unit-testing a controller](#unit-testing-a-controller)
  - [Sync logic](#sync-logic)
  - [Async logic](#async-logic)
  - [Intermediate states](#intermediate-states)
  - [update() and listeners](#update-and-listeners)
- [Faking dependencies](#faking-dependencies)
- [Lifecycle](#lifecycle)
- [Reactive values on their own](#reactive-values-on-their-own)
- [Workers](#workers)
- [Widget tests](#widget-tests)
  - [Obx](#obx)
  - [GetBuilder](#getbuilder)
  - [Obl](#obl)
  - [GetInWidget scoping and disposal](#getinwidget-scoping-and-disposal)
  - [Timers: debounce and throttle](#timers-debounce-and-throttle)
  - [ObxError](#obxerror)
- [Generated state](#generated-state)
- [Hooks](#hooks)
- [Disposal and leak tests](#disposal-and-leak-tests)
- [A complete worked example](#a-complete-worked-example)
- [Pitfalls](#pitfalls)
- [Checklist](#checklist)

---

## Setup

```yaml
dev_dependencies:
  flutter_test:
    sdk: flutter
```

Nothing else is required. Put this at the top of `main()` in any test file that
uses controllers outside `testWidgets`:

```dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // ...
}
```

Controllers schedule `onReady()` with a post-frame callback, which needs a
binding. `rxget` will create one on demand, but initialising the test binding
explicitly keeps unit and widget tests in the same file working together.

## Test isolation: setUp and tearDown

The container is **global**. Anything a test registers is visible to the next
test unless you remove it.

```dart
tearDown(Get.reset);
```

`Get.reset()` (an alias for `Get.resetInstance()`) calls `onClose()` on every
lifecycle instance that was created — **permanent ones included**, newest
first — and then empties the registry. Each controller's `onClose()` closes its
state, so workers, streams and reactive values from one test cannot leak into
the next. Lazy registrations that were never built have nothing to close and are
simply dropped. Instances handed out by `Get.spawn` are not tracked by the
container and are not closed.

Because the container is global, tests that share one isolate cannot run
concurrently against different registrations. `flutter test` runs files in
separate isolates, so this only matters within a file.

## What a test can and cannot touch

```dart
// lib/counter_controller.dart
class _CounterState extends GetxState { final _count = 0.obs; int get count => _count.value; ... }
class CounterController extends GetxController<_CounterState> { ... }
```

From a test file (a different library):

| Action                                   | Allowed? |
| ---------------------------------------- | -------- |
| `controller.state.count` (public getter) | yes      |
| `controller.increment()`                 | yes      |
| `controller.state._count.value = 3`      | **no** — private to the controller's library |
| `_CounterState()`                        | **no**   |

That is by design: tests drive state through the same methods the UI uses, so
they test behaviour, not implementation. To start a controller in a particular
state, give it constructor parameters (`CounterController({int initial = 0})`)
or a fake that returns the data you want.

## Unit-testing a controller

### Sync logic

```dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  test('increment adds one', () {
    final c = Get.put(CounterController());
    c.increment();
    expect(c.state.count, 1);
  });
}
```

`Get.put` runs `onInit()` immediately. You can also skip the container:

```dart
final c = CounterController()..onStart(); // onStart() runs onInit() once
c.increment();
expect(c.state.count, 1);
c.onDelete();                             // runs onClose() once
```

### Async logic

```dart
test('load fills todos', () async {
  final c = Get.put(TodoController(FakeTodoRepository()));
  await c.load();
  expect(c.state.todos, ['a', 'b']);
  expect(c.state.error, isNull);
});

test('load records the error', () async {
  final repo = FakeTodoRepository()..error = Exception('offline');
  final c = Get.put(TodoController(repo));
  await c.load();
  expect(c.state.error, contains('offline'));
  expect(c.state.loading, isFalse);
});
```

Return the `Future` from controller methods that do async work, so tests can
`await` them. A method kicked off from `onInit()` cannot be awaited — expose it
publicly and call it from the test, or use a `Completer` in the fake.

### Intermediate states

Check what is true **while** the work is in flight by not awaiting straight
away:

```dart
test('loading is true while in flight', () async {
  final c = Get.put(TodoController(FakeTodoRepository()));
  final pending = c.load();
  expect(c.state.loading, isTrue);
  await pending;
  expect(c.state.loading, isFalse);
});
```

For full control, have the fake return a `Completer`'s future and complete it
from the test.

### update() and listeners

A `GetxController` is a `Listenable`. `update()` notifies synchronously:

```dart
test('toggleShowDone calls update()', () {
  final c = Get.put(TodoController(FakeTodoRepository()));
  var notified = 0;
  final remove = c.addListener(() => notified++);

  c.toggleShowDone();

  expect(notified, 1);
  expect(c.state.showDone, isTrue);
  remove();
});
```

For `update(['id'])`, use `c.addListenerId('id', listener)`.

## Faking dependencies

Prefer **constructor injection** and pass the fake directly:

```dart
final c = TodoController(FakeTodoRepository());
```

When production code resolves collaborators from the container, register the
fake **under the abstract type** before the controller is created:

```dart
setUp(() {
  Get.put<TodoRepository>(FakeTodoRepository());
});

test('uses the fake', () {
  final c = Get.put(TodoController(Get.find<TodoRepository>()));
  ...
});
```

- `Get.put` does **not** overwrite an existing registration (it keeps the old
  instance and logs a warning in debug). If something
  registered the real implementation first, use
  `Get.replace<TodoRepository>(FakeTodoRepository())`.
- Register under the type the code looks up: `Get.put<TodoRepository>(fake)`,
  not `Get.put(fake)` (which registers `FakeTodoRepository`).
- Hand-written fakes are usually enough. `mocktail`/`mockito` work too — rxget
  has no special requirements.

## Lifecycle

```dart
test('onInit runs on put, onClose on delete', () {
  final c = Get.put(TodoController(FakeTodoRepository()));
  expect(c.initialized, isTrue);

  Get.delete<TodoController>();

  expect(c.isClosed, isTrue);
  expect(Get.isRegistered<TodoController>(), isFalse);
});
```

- `onReady()` runs one frame after `onInit()`. A plain `test()` draws no frames,
  so `onReady()` **never runs there**. Test it with `testWidgets` (it runs after
  the first `pumpWidget`), or move the logic into a method you call directly.
  If the controller is closed before that first frame, `onReady()` is skipped.
- Lazy registrations do not run `onInit()` until the first `Get.find`.
  `Get.isPrepared<T>()` is `true` until then.
- Deleting a controller closes its state, so reading state values afterwards
  returns the last values, and writing them is silently ignored. Assert on
  `isClosed`, not on values.

## Reactive values on their own

Count notifications with `addListener` (synchronous):

```dart
test('RxList notifies per operation', () {
  final items = <int>[].obs;
  var n = 0;
  items.addListener(() => n++);

  items.add(1);
  items.addAll([2, 3]);

  expect(n, 2);
  items.close();
});

test('equal writes do not notify', () {
  final x = 0.obs;
  var n = 0;
  x.addListener(() => n++);
  x.value = 1;
  x.value = 1;
  expect(n, 1);
  x.close();
});
```

`RxList`/`RxMap`/`RxSet` emit the **same** collection object on every change.
If you capture emitted collections in a list, every captured entry is the same
(latest) object. Count notifications, or copy (`[...list]`) inside the
listener.

## Workers

Worker callbacks (`ever`, `everAll`, `once`) run in a microtask **after** the
write. Let the event loop turn before asserting:

```dart
test('ever sees each distinct change', () async {
  final x = 0.obs;
  final seen = <int>[];
  final w = ever<int>(x, seen.add);

  x.value = 1;
  x.value = 1; // equal: no event
  x.value = 2;
  expect(seen, isEmpty);                     // not delivered yet

  await Future<void>.delayed(Duration.zero);
  expect(seen, [1, 2]);

  x.refresh();                               // always notifies
  await Future<void>.delayed(Duration.zero);
  expect(seen, [1, 2, 2]);

  w.dispose();
  x.close();
});
```

`once`, `everAll`, the `condition:` parameter, `rx.listen(...)` and
`rx.stream` are tested the same way. In a widget test, `await tester.pump()`
also flushes microtasks; with `fake_async`, use `async.flushMicrotasks()` (or
`async.elapse(...)`, which flushes them too).

Debounce/throttle built from `ever` + `Timer` need fake time — see
[below](#timers-debounce-and-throttle).

## Widget tests

A reusable harness:

```dart
Widget harness(Widget child) => MaterialApp(home: Scaffold(body: child));

Widget todoScreen() => harness(
      GetInWidget(
        dependencies: [
          GetIn<TodoController>(() => TodoController(Get.find())),
        ],
        child: const TodoView(),
      ),
    );
```

### Obx

Outside a frame, a write marks the `Obx` dirty immediately (like `setState`).
Change state, then `pump()` once:

```dart
testWidgets('adding a todo updates the count', (tester) async {
  await tester.pumpWidget(todoScreen());
  expect(find.text('count: 0'), findsOneWidget);

  await tester.tap(find.text('add'));
  await tester.pump();

  expect(find.text('count: 1'), findsOneWidget);
});
```

You can also drive the controller directly:
`Get.find<TodoController>().add('x'); await tester.pump();`.

### GetBuilder

```dart
testWidgets('GetBuilder rebuilds on update()', (tester) async {
  await tester.pumpWidget(todoScreen());

  Get.find<TodoController>().toggleShowDone();
  await tester.pump();

  expect(find.text('showDone: true'), findsOneWidget);
});
```

### Obl

```dart
testWidgets('Obl runs its effect on build and on change', (tester) async {
  final flag = false.obs;
  final seen = <bool>[];

  await tester.pumpWidget(MaterialApp(
    home: Obl(() => seen.add(flag.value), child: const SizedBox()),
  ));
  expect(seen, [false]);          // initial run

  flag.value = true;
  await tester.pump();
  expect(seen, [false, true]);

  await tester.pumpWidget(const SizedBox());
  flag.close();
});
```

The effect does **not** run synchronously on the write — it runs on the next
`tester.pump()`. For a snackbar effect, assert with `find.byType(SnackBar)`
after `await tester.pump()`.

### GetInWidget scoping and disposal

```dart
testWidgets('controller lives and dies with the screen', (tester) async {
  await tester.pumpWidget(todoScreen());
  final c = Get.find<TodoController>();
  expect(c.isClosed, isFalse);

  await tester.pumpWidget(const SizedBox()); // unmount the scope

  expect(c.isClosed, isTrue);
  expect(Get.isRegistered<TodoController>(), isFalse);
});
```

Lazy `GetIn`s are not built until something calls `Get.find`. To assert on
"not created yet", check `Get.isPrepared<T>()`.

### Timers: debounce and throttle

rxget has no `debounce`/`interval` workers; a controller builds them from
`ever` and its own `Timer` (see [workers.md](workers.md#debounce-and-throttle)),
cancelling the timer in `onClose()`. Inside `testWidgets`, timers are fake and
advance with `pump(duration)`:

```dart
testWidgets('search is debounced by 300 ms', (tester) async {
  await tester.pumpWidget(todoScreen());
  final c = Get.find<TodoController>();

  c.setQuery('a');
  await tester.pump(const Duration(milliseconds: 100));
  c.setQuery('ab');
  await tester.pump(const Duration(milliseconds: 299));
  expect(c.searches, 0);

  await tester.pump(const Duration(milliseconds: 1));
  expect(c.searches, 1);
});
```

> A `Timer` your code created that is still pending at the end of a
> `testWidgets` body fails the test with *"A Timer is still pending even after
> the widget tree was disposed"*. That check runs **before** `tearDown`, so
> clean up inside the test body: unmount the scope or `Get.delete` the
> controller (its `onClose()` cancels the timer), or `pump` past the delay.

Outside widget tests, use the [`fake_async`](https://pub.dev/packages/fake_async)
package (add it to `dev_dependencies`):

```dart
test('search is debounced', () {
  fakeAsync((async) {
    final c = Get.put(TodoController(FakeTodoRepository()));

    c.setQuery('a');
    async.elapse(const Duration(milliseconds: 100));
    c.setQuery('ab');
    async.elapse(const Duration(milliseconds: 300));

    expect(c.searches, 1);
    Get.delete<TodoController>(); // cancels any pending timer
  });
});
```

### ObxError

```dart
testWidgets('Obx with no reactive read throws', (tester) async {
  await tester.pumpWidget(MaterialApp(home: Obx(() => const Text('x'))));
  expect(tester.takeException(), isA<ObxError>());
});
```

## Generated state

State produced by `rxget_generator` is tested exactly like hand-written state —
through the controller. Make sure `build_runner` has run before `flutter test`
(CI: `dart run build_runner build --delete-conflicting-outputs`), and commit
or regenerate the `.g.dart` files consistently.

The generator's own output is tested in `packages/rxget_generator/test` with
`source_gen_test`.

## Hooks

```dart
testWidgets('useGetIn registers and disposes', (tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: HookBuilder(builder: (context) {
        final c = useGetIn(GetIn<TodoController>(
          () => TodoController(Get.find()),
        ));
        return Text('count: ${c.state.todos.length}');
      }),
    ),
  );
  expect(Get.isRegistered<TodoController>(), isTrue);

  await tester.pumpWidget(const SizedBox());
  expect(Get.isRegistered<TodoController>(), isFalse);
});
```

## Disposal and leak tests

Assert that every reactive value a state owns is closed by the controller:

```dart
testWidgets('leaving the screen closes everything', (tester) async {
  await tester.pumpWidget(todoScreen());
  final c = Get.find<TodoController>();

  await tester.pumpWidget(const SizedBox());

  expect(c.isClosed, isTrue);
  // Writes after close are ignored; no exception, no rebuild.
});
```

In debug builds, using a closed value from an `Obx`, or closing it twice, throws
a `FlutterError` naming where the value was declared and where it was closed.
Those errors surface in widget tests through `tester.takeException()` — a
useful regression test when you suspect a value is closed too early.

## A complete worked example

```dart
// lib/todo/todo_controller.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rxget/rxget.dart';

abstract class TodoRepository {
  Future<List<String>> fetch();
}

class _TodoState extends GetxState {
  final _todos = <String>[].obs;
  final _loading = false.obs;
  final _error = Rxn<String>();
  final _query = ''.obs;
  bool showDone = false;

  List<String> get todos => _todos;
  bool get loading => _loading.value;
  String? get error => _error.value;
  String get query => _query.value;

  @override
  void onClose() {
    _todos.close();
    _loading.close();
    _error.close();
    _query.close();
  }
}

class TodoController extends GetxController<_TodoState> {
  TodoController(this._repo);
  final TodoRepository _repo;

  @override
  final state = _TodoState();

  late final Worker _queryWorker;
  Timer? _debounce;
  int searches = 0;

  @override
  void onInit() {
    super.onInit();
    _queryWorker = ever<String>(state._query, (_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () => searches++);
    });
  }

  Future<void> load() async {
    state._loading.value = true;
    state._error.value = null;
    try {
      state._todos.assignAll(await _repo.fetch());
    } catch (e) {
      state._error.value = '$e';
    } finally {
      state._loading.value = false;
    }
  }

  void add(String t) => state._todos.add(t);
  void setQuery(String q) => state._query.value = q;

  void toggleShowDone() {
    state.showDone = !state.showDone;
    update();
  }

  @override
  void onClose() {
    _queryWorker.dispose();
    _debounce?.cancel();
    super.onClose();
  }
}

class TodoView extends StatelessWidget {
  const TodoView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<TodoController>();
    return Column(
      children: [
        Obx(() => Text('count: ${c.state.todos.length}')),
        GetBuilder<TodoController>(
          builder: (c) => Text('showDone: ${c.state.showDone}'),
        ),
        TextButton(onPressed: () => c.add('x'), child: const Text('add')),
      ],
    );
  }
}
```

```dart
// test/todo/todo_controller_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';
import 'package:my_app/todo/todo_controller.dart';

class FakeTodoRepository implements TodoRepository {
  List<String> result = ['a', 'b'];
  Object? error;

  @override
  Future<List<String>> fetch() async {
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeTodoRepository repo;

  setUp(() {
    repo = FakeTodoRepository();
    Get.put<TodoRepository>(repo);
  });

  tearDown(Get.reset); // closes every controller, then clears the container

  group('TodoController', () {
    late TodoController c;
    setUp(() => c = Get.put(TodoController(Get.find())));

    test('starts empty', () {
      expect(c.state.todos, isEmpty);
      expect(c.state.loading, isFalse);
    });

    test('load fills todos', () async {
      await c.load();
      expect(c.state.todos, ['a', 'b']);
    });

    test('load records errors', () async {
      repo.error = Exception('offline');
      await c.load();
      expect(c.state.error, contains('offline'));
      expect(c.state.loading, isFalse);
    });

    test('delete closes the controller', () {
      Get.delete<TodoController>();
      expect(c.isClosed, isTrue);
    });
  });

  group('TodoView', () {
    Widget screen() => MaterialApp(
          home: Scaffold(
            body: GetInWidget(
              dependencies: [
                GetIn<TodoController>(() => TodoController(Get.find())),
              ],
              child: const TodoView(),
            ),
          ),
        );

    testWidgets('add updates the count', (tester) async {
      await tester.pumpWidget(screen());
      await tester.tap(find.text('add'));
      await tester.pump();
      expect(find.text('count: 1'), findsOneWidget);
    });

    testWidgets('search is debounced', (tester) async {
      await tester.pumpWidget(screen());
      final c = Get.find<TodoController>();
      c.setQuery('a');
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.searches, 1);
    });

    testWidgets('leaving the screen disposes the controller', (tester) async {
      await tester.pumpWidget(screen());
      final c = Get.find<TodoController>();
      await tester.pumpWidget(const SizedBox());
      expect(c.isClosed, isTrue);
    });
  });
}
```

## Pitfalls

| Symptom | Cause | Fix |
| ------- | ----- | --- |
| A test passes alone, fails in the suite | Registrations leak between tests | `tearDown(Get.reset)` |
| Fake is ignored | Real implementation registered first, `put` does not overwrite | Register the fake earlier, or `Get.replace` |
| `Get.find<Repo>()` throws with a fake registered | Registered as the concrete type | `Get.put<Repo>(FakeRepo())` |
| `onReady()` logic not running | Plain `test()` draws no frames | `testWidgets`, or call the method directly |
| Worker / `listen` callback "didn't fire" | Workers and streams deliver in a later microtask | `await Future<void>.delayed(Duration.zero)` (or `pump` / `flushMicrotasks`) before asserting |
| UI didn't change after a write | No frame pumped | `await tester.pump()` |
| "A Timer is still pending" | A `Timer` your code started is still running at test end | `Get.delete` the controller (cancels it in `onClose`) or `pump` past the delay, inside the test body |
| Captured list events all equal | Rx collections emit the same object | Count notifications or copy in the listener |
| `ObxError` in a widget test | `Obx`/`Obl` read nothing reactive | Read the `Rx` (via its getter) inside the builder |
| Cannot set up state in a test | `_state` is private | Constructor parameters, or a fake that returns the data |

## Checklist

- [ ] `TestWidgetsFlutterBinding.ensureInitialized()` at the top of `main()`.
- [ ] `tearDown(Get.reset)` in every file that registers anything.
- [ ] Fakes registered under the abstract type, before the controller.
- [ ] Async controller methods return `Future`s.
- [ ] Every controller method that changes state has a unit test.
- [ ] Each screen has a widget test for its main interaction and one for
      disposal on unmount.
- [ ] Timer-based logic (debounce, throttle) is tested with fake time, and the timer is cancelled or elapsed inside the test body.
