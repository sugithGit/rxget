# rxget

[![pub](https://img.shields.io/pub/v/rxget?label=pub&color=blue)](https://pub.dev/packages/rxget)
[![GitHub](https://img.shields.io/github/stars/sugithGit/rxget?style=social)](https://github.com/sugithGit/rxget)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](https://opensource.org/licenses/MIT)

**Reactive state management and dependency injection for Flutter — the good
parts of GetX, with ownership and disposal built in.**

rxget is a fork of GetX that keeps `.obs`, `Obx`, `GetBuilder`, the
`Get.put`/`Get.find` container, workers and the controller lifecycle — and
removes routing, dialogs, HTTP, translations and utils. It adds a typed,
private state per controller, widget-scoped dependency lifetimes, and tooling
(a code generator and lint rules) that enforces the rules. It depends on
nothing but the Flutter SDK.

```dart
part 'counter_controller.g.dart';

@getxState                       // schema: rxget_generator writes _CounterState
class CounterState {
  CounterState({this.count = 0});
  int count;
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState(); // generated: private Rx fields + onClose()

  void increment() => state._count.value++;
}

// In a widget:
Obx(() => Text('${Get.find<CounterController>().state.count}'));
```

> **Use rxget with its code generator and lint plugin.** rxget's ownership
> model only prevents GetX's memory leaks if every `Rx` is closed. Without the
> generator and the analyzer plugin nothing stops you from writing an `Rx` the
> state forgets to close — the same leak you get in GetX. See
> [Recommended setup](#recommended-setup-generator--lints).

---

## Contents

- [Philosophy](#philosophy)
- [Install](#install)
- [Recommended setup: generator + lints](#recommended-setup-generator--lints)
- [The three-layer rule](#the-three-layer-rule)
- [A complete app](#a-complete-app)
- [GetxState](#getxstate)
- [GetxController](#getxcontroller)
- [Reactive types](#reactive-types)
- [The four widgets](#the-four-widgets)
- [Workers](#workers)
- [Dependency injection](#dependency-injection)
- [Lifecycle](#lifecycle)
- [Testing](#testing)
- [Performance](#performance)
- [Migrating from GetX](#migrating-from-getx)
- [For AI coding agents](#for-ai-coding-agents)
- [Documentation index](#documentation-index)

---

## Philosophy

1. **State is owned.** Reactive values live in a private `GetxState`, owned by
   one controller. The controller is the only writer.
2. **Reactivity is an implementation detail.** Views read plain getters
   (`state.count`), never `Rx` objects.
3. **Disposal is structural.** The controller calls `GetxState.onClose()` for
   you, the generator writes that `onClose()` so it closes every `Rx`, and
   `GetInWidget` deletes what it registered.
4. **Lifetime follows the widget tree**, not routes.
5. **A library, not a framework.** Bring your own router, HTTP client and i18n.
6. **Rules are enforced by tooling** — an assertion, three lint rules and a
   generator.
7. **Don't hand-write what can be generated.** State classes come from a
   `@getxState` schema via `rxget_generator`, for developers and agents alike.
   A hand-written `onClose()` can silently miss an `Rx`; a generated one
   cannot. Hand-written state is reserved for what the generator cannot
   express.
8. **Errors point at your code.** "Used after close" errors name where the value
   was declared and where it was closed.

Read more: [philosophy.md](documentation/en_US/philosophy.md).

## Install

```yaml
dependencies:
  rxget: ^2.0.0
  rxget_annotation: ^0.0.2

dev_dependencies:
  build_runner: ^2.17.1
  rxget_generator: ^1.0.3
```

Requires Dart ≥ 3.9 and Flutter ≥ 3.22 (the lint plugin needs Dart ≥ 3.10).

```dart
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';
```

| Package | Purpose | |
| ------- | ------- | - |
| [`rxget`](https://pub.dev/packages/rxget) | The library | required |
| [`rxget_annotation`](https://pub.dev/packages/rxget_annotation) + [`rxget_generator`](https://pub.dev/packages/rxget_generator) | Generate `GetxState` classes from a schema | **recommended** |
| `rxget_lint` (in the [repo](https://github.com/sugithGit/rxget/tree/master/packages/rxget_lint)) | Analyzer plugin enforcing the ownership rules | **recommended** |
| [`hooks_rxget`](https://pub.dev/packages/hooks_rxget) | `useGetIn` for `flutter_hooks` | optional |

## Recommended setup: generator + lints

rxget fixes GetX's memory problems by giving every `Rx` an owner — a private
`GetxState` — and closing that state when the controller closes. That only
works if **every** `Rx` is (1) declared inside a `GetxState` and (2) closed in
its `onClose()`. The library alone cannot check either:

| Mistake | Library alone | + lint plugin | + generator |
| ------- | ------------- | ------------- | ----------- |
| `Rx` field on a controller, service or widget, owned by nobody | compiles, leaks | **warning** (`avoid_rx_outside_getx_state`) | — |
| Public `Rx` field a view can write | compiles | **warning** (`avoid_public_rx_declaration`) | never generated |
| Public state class a view can construct | debug assert at runtime | **warning** (`getx_state_must_be_private`) | always private |
| `Rx` added to a state but not closed in `onClose()` | compiles, leaks | not detected | **impossible** — `onClose()` is generated from the field list |

`onClose()` being abstract only forces the method to exist; nothing checks what
it closes. A hand-written state that misses one `Rx` leaks it exactly like a
GetX controller does. So:

1. **Generate every state.** Write a `@getxState` schema, run
   `dart run build_runner build -d` (or `watch -d`), and never edit `*.g.dart`.
   Do not hand-write `GetxState` classes, their getters or their `onClose()`.
2. **Turn on the lint plugin** so `Rx` fields outside a state, public `Rx`
   fields and public state classes are flagged in the editor and in CI:

   ```yaml
   # analysis_options.yaml
   plugins:
     rxget_lint:
       path: /absolute/path/to/rxget/packages/rxget_lint  # not on pub.dev yet
   ```

3. **Hand-write only what the generator cannot express** (a custom `Rx`
   subtype, a `debugLabel`), with a comment saying why — and close every `Rx`
   you declare in that state's `onClose()`.

Schema → generated state:

```dart
// counter_controller.dart
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'counter_controller.g.dart';

@getxState
class CounterState {
  CounterState({this.count = 0, this.isEditing = false});
  int count;          // → final Rx<int> _count      + getter/setter, closed
  String? avatar;     // → final Rxn<String> _avatar + getter/setter, closed
  @update
  bool isEditing;     // → plain field (shown with GetBuilder + update())
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();
  void increment() => state._count.value++;
}
```

```dart
// counter_controller.g.dart — GENERATED, DO NOT EDIT
class _CounterState extends GetxState {
  // … private Rx fields, public getters and setters …
  @override
  void onClose() {
    _count.close();
    _avatar.close();
  }
}
```

Derived values go in an `extension` on the generated class:

```dart
extension CounterStateX on _CounterState {
  bool get isEmpty => count == 0;
}
```

Full schema rules: [rxget_generator](https://pub.dev/packages/rxget_generator).
Rules and quick fixes:
[rxget_lint](https://github.com/sugithGit/rxget/tree/master/packages/rxget_lint).

## The three-layer rule

```
State (private)   → owns Rx fields, exposes getters, closes in onClose()
Controller        → the only writer; logic and side effects
Widgets           → read controller.state.<getter>, call controller methods
```

State and controller live in the same library (one file, or a `part`), so the
controller can write `state._x` while views cannot.

## A complete app

```dart
// lib/main.dart
import 'package:flutter/material.dart';
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'main.g.dart'; // dart run build_runner build -d

@getxState
class CounterState {
  CounterState({this.count = 0});
  int count;
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++;
}

void main() => runApp(const MaterialApp(home: CounterPage()));

class CounterPage extends StatelessWidget {
  const CounterPage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetInWidget(
      dependencies: [GetIn<CounterController>(() => CounterController())],
      child: const CounterView(),
    );
  }
}

class CounterView extends StatelessWidget {
  const CounterView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<CounterController>();
    return Scaffold(
      body: Center(child: Obx(() => Text('${c.state.count}'))),
      floatingActionButton: FloatingActionButton(
        onPressed: c.increment,
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

When `CounterPage` leaves the tree, the controller's `onClose()` runs, which
calls the generated `_CounterState.onClose()` and closes `_count`.

## GetxState

Generate it (see [Recommended setup](#recommended-setup-generator--lints)).
This is the shape the generator produces, and what a hand-written state must
look like in the rare case you need one:

```dart
class _ProfileState extends GetxState {
  final _name = ''.obs;
  final _tags = <String>[].obs;
  final _avatar = Rxn<String>();
  bool isEditing = false;            // plain field, shown with GetBuilder

  String get name => _name.value;
  List<String> get tags => _tags;
  String? get avatar => _avatar.value;

  @override
  void onClose() {
    _name.close();
    _tags.close();
    _avatar.close();
  }
}
```

- Private class, private `final` `Rx` fields, public getters.
- `onClose()` must close **every** `Rx` the state declares. The compiler only
  checks that the method exists, not what it closes — which is why states are
  generated.

## GetxController

```dart
class ProfileController extends GetxController<_ProfileState> {
  ProfileController(this._repo);
  final ProfileRepository _repo;

  @override
  final state = _ProfileState();   // a field — never a getter that builds a new state

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    final p = await _repo.fetch();
    state._name.value = p.name;
    state._tags.assignAll(p.tags);
  }

  void toggleEditing() {
    state.isEditing = !state.isEditing;
    update();                      // rebuild GetBuilder<ProfileController>
  }
}
```

- `GetxController<T extends GetxState>` asserts `T` is private.
- Its `onClose()` calls `state.onClose()`; call `super.onClose()` if you override it.
- `update([ids, condition])` rebuilds `GetBuilder`s (optionally by id).
- It is the only controller base class. A service that needs
  `onInit`/`onClose` is a `GetxController<_State>` too, its state holding the
  status it exposes; a service with no lifecycle is a plain class.

More: [state_management.md](documentation/en_US/state_management.md).

## Reactive types

```dart
0.obs; 0.0.obs; 'a'.obs; true.obs;          // RxInt, RxDouble, RxString, RxBool
<int>[].obs; <String, int>{}.obs; <int>{}.obs; // RxList, RxMap, RxSet
User().obs; Rx<User>(user); Rxn<User>();      // objects, nullable
RxnInt(); RxnString(); RxnBool(); RxnDouble(); RxNum(0); RxnNum();
```

- `x.value` reads/writes; writing an equal value does not notify;
  `x.trigger(v)` and `x.refresh()` always notify.
- Collections notify on every mutating call (`add`, `remove`, `[]=`, `sort`,
  `assignAll`, …). `RxList()`, `RxMap()` and `RxSet()` with no argument are
  **unmodifiable** — start from a literal.
- Objects: mutate in place with `x.update((u) => u!..name = 'b')` (always
  notifies), or assign a new instance.
- Streams: `listen`, `listenAndPump`, `stream`, `bindStream` (cancelled when
  the value is closed).
- `close()` releases everything; writes after close are ignored.
- `debugLabel` names a value in error messages.

## The four widgets

| Widget        | Purpose |
| ------------- | ------- |
| `Obx(() => …)` | Rebuilds when the reactive values read in the builder change |
| `Obl(() { … }, child: …)` | Runs a side effect when values it read change; does not rebuild |
| `GetBuilder<T>(builder: (c) => …)` | Rebuilds when the controller calls `update()` / `update([id])` |
| `GetInWidget(dependencies: […], child: …)` | Scopes dependency lifetimes to a subtree |

```dart
Obx(() => Text(c.state.name));

Obl(
  () {
    final e = c.state.error;
    if (e != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e)));
  },
  child: const Form(),
);

GetBuilder<ProfileController>(
  id: 'header',
  builder: (c) => Text(c.state.isEditing ? 'Editing' : 'Viewing'),
);
```

An `Obx`/`Obl` that reads nothing reactive throws `ObxError`. More:
[widgets.md](documentation/en_US/widgets.md).

## Workers

```dart
late final Workers _workers;
Timer? _debounce; // import 'dart:async'

@override
void onInit() {
  super.onInit();
  _workers = Workers([
    ever<int>(state._count, (v) => debugPrint('count: $v')),
    once<int>(state._count, (_) => debugPrint('first change')),
    // Debounce: ever + a Timer the controller owns.
    ever<String>(state._query, (q) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () => search(q));
    }),
  ]);
}

@override
void onClose() {
  _workers.dispose();
  _debounce?.cancel();
  super.onClose();
}
```

`ever`, `once` and `everAll` run their callback in a microtask after the write
(every write is delivered, in order). There are no `debounce`/`interval` workers — build them from `ever` and a
`Timer` that `onClose()` cancels.

More: [workers.md](documentation/en_US/workers.md).

## Dependency injection

Scoped to a subtree:

```dart
GetInWidget(
  dependencies: [
    GetIn<ProfileRepository>(() => HttpProfileRepository()),
    GetIn<ProfileController>(() => ProfileController(Get.find())),
    GetIn<ChatController>(() => ChatController(), tag: 'support', lazy: false),
  ],
  child: const ProfileView(),
)
```

`GetIn` is lazy by default. Scopes asking for the same type and tag share one
instance, deleted when the **last** of them unmounts (in any order); instances
registered with `Get.put`/`Get.lazyPut` are never deleted by a scope. `GetInWidget` registers
once at mount and disposes in reverse order at unmount; to swap its
dependencies, give it a new `Key`.

The container:

| Method | Does |
| ------ | ---- |
| `Get.put<S>(s, {tag, permanent})` | Register an instance (ignored if already registered) and start it |
| `Get.lazyPut<S>(() => s, {tag, fenix, permanent})` | Register a factory; build on first `find` |
| `Get.spawn<S>(() => s, {tag, permanent})` | New instance on every `find` |
| `Get.putOrFind<S>(() => s, {tag})` | Existing instance, or register one |
| `Get.find<S>({tag})` / `Get.findOrNull<S>({tag})` | Look up |
| `Get.delete<S>({tag, force})` | Close (`onClose`) and remove |
| `Get.deleteAll({force})` | Delete everything |
| `Get.replace<P>(child, {tag})` / `Get.lazyReplace` | Swap an implementation |
| `Get.reload<S>({tag, force})` / `Get.reloadAll({force})` | Drop the instance so the next `find` rebuilds it (`reload` closes it first; `reloadAll` does not call `onClose`) |
| `Get.isRegistered<S>()` / `Get.isPrepared<S>()` / `Get.getInstanceInfo<S>()` | Inspect |
| `Get.reset()` | Close every created instance (`onClose`, permanent included), then empty the registry |

`permanent: true` survives `delete` (unless `force`); `fenix: true` keeps the
factory after `delete`. There is no `Get.putAsync` (await, then `put`) and no
`Get.create` (use `spawn`).

More: [dependency_management.md](documentation/en_US/dependency_management.md).

## Lifecycle

`onInit()` (when first handed out) → `onReady()` (one frame later) →
`onClose()` (when deleted). Flags: `initialized`, `isClosed`.

More: [lifecycle.md](documentation/en_US/lifecycle.md).

## Testing

```dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(Get.reset); // closes every controller, then empties the container

  test('increment', () {
    final c = Get.put(CounterController());
    c.increment();
    expect(c.state.count, 1);
  });

  testWidgets('shows the count', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CounterPage()));
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
  });
}
```

Key facts: tests read `state` getters and drive changes through controller
methods; register fakes under the abstract type; workers run in a microtask
after the write (yield before asserting);
one `await tester.pump()` shows `Obx`/`GetBuilder` changes; `onReady()` needs a
frame. Full guide:
[testing.md](documentation/en_US/testing.md).

## Performance

Measured in one release-mode Flutter app running the same scenarios on every
library (Apple M4, Flutter 3.47.5, 2026-12-06; get 4.7.3, flutter_bloc 9.1.2,
flutter_riverpod 3.5.0, mobx 2.7.0 + flutter_mobx 2.4.0; median of 3×7 runs).

| Metric (lower is better) | rxget | GetX | Bloc | Riverpod | MobX |
| --- | ---: | ---: | ---: | ---: | ---: |
| Heap per state (bytes) | **258** | 626 | 306 | 1,439 | 1,138 |
| Create 100k states (ms) | **16.0** | 41.0 | 21.4 | 180.4 | 115.6 |
| Dispose 100k states (ms) | 11.0 | 47.4 | 96.1 | 95.5 | **6.2** |
| Notify, 1M writes (ms) | 11.7 | **10.4** | 49.6 | 257.4 | 573.2 |
| 1M dependency lookups (ms) | **20.4** | 620.1 | n/a | 114.3 | n/a |
| Frame, 1 of 1000 widgets updated (ms) | 1.45 | 1.53 | 1.77 | 1.50 | 1.72 |
| Stale rebuilds (of 99) | **0** | 99 | **0** | **0** | **0** |
| Packages beyond Flutter SDK | **0** | 1 | 3 | 25 | 2 |

How rxget compares:

- **Leanest and fastest to create of all five:** 258 bytes per reactive value
  with a listener, 100k created in 16 ms.
- **vs GetX:** `Get.find` ~30× faster, creation 2.6×, disposal 4.3×, 2.4× less
  memory, and no stale rebuilds (a GetX `Obx` keeps rebuilding for variables
  it no longer reads). GetX still leads raw notification by 1.3 ns per write.
- **vs Riverpod:** notifications ~22× faster, creation 11×, disposal 9×,
  lookups 5.6×, 5.6× less memory.
- **vs MobX:** notifications ~49× faster, creation 7×, 4.4× less memory. MobX
  disposes faster.
- **vs Bloc:** notifications 4× faster, disposal 9×, creation 1.3×, 16% less
  memory.
- **Frame build time is equal within noise** across all five. Flutter's own
  build work dominates, so choose on design, not frame time.

Compared with the previous measurement (2026-12-05), rxget itself went from 818
to 258 bytes per state, and became 2.4× faster to create, 1.6× faster to notify
and 1.4× faster to dispose, with behaviour unchanged.

Source, method and raw results:
[benchmarks/state_management_comparison](https://github.com/sugithGit/rxget/tree/master/benchmarks/state_management_comparison).

## Migrating from GetX

What carries over unchanged: `.obs`, `Obx`, `GetBuilder`, `update([ids])`, the
container API, workers, `onInit/onReady/onClose`.

What changes:

- `GetxController` → `GetxController<_PrivateState>`; fields move into the state.
- `Bindings` → `GetInWidget`; `GetView` → `StatelessWidget` + `Get.find`;
  `GetX<T>` → `GetInWidget` + `Obx`; `RxController` → `GetxController<_State>`;
  `StateMixin` → `loading`/`error` fields; `Get.putAsync` → await + `put`;
  `Get.create` → `spawn`.
- Routing, snackbars/dialogs, `GetConnect`, translations, utils → Flutter and
  ecosystem packages (`go_router`, `ScaffoldMessenger` via `Obl`, `dio`, `intl`).

Why: owned and auto-disposed state, single-writer controllers, tree-scoped
lifetimes that work with any router, useful disposal errors, enforced rules,
and a dependency-free package.

Step-by-step guide with an API mapping table:
[migration_from_getx.md](documentation/en_US/migration_from_getx.md).

## For AI coding agents

If you are an agent writing rxget code: **generate every state** from a
`@getxState` schema with `rxget_generator` — never hand-write a `GetxState` or
its `onClose()`, never edit `*.g.dart`, and add the generator (and ask for the
`rxget_lint` plugin) if the project lacks them. Every `Rx` is a private `final`
field of a private `GetxState`, closed in its `onClose()`; controllers are
`GetxController<_State>` with `final state = _State();`; only controllers write;
views read getters inside `Obx`; screens get controllers from `GetInWidget`;
GetX routing/dialog/`GetView`/`StateMixin`/`Bindings` APIs do not exist.
Templates, decision tables and a mistake catalogue:
[agents.md](documentation/en_US/agents.md).

## Documentation index

| Guide | |
| ----- | - |
| [Philosophy](documentation/en_US/philosophy.md) | Why rxget is shaped the way it is |
| [State management](documentation/en_US/state_management.md) | GetxState, controllers, reactive types, update() |
| [Widgets](documentation/en_US/widgets.md) | Obx, Obl, GetBuilder, GetInWidget |
| [Workers](documentation/en_US/workers.md) | ever, once, everAll; debounce/throttle with a Timer |
| [Dependency management](documentation/en_US/dependency_management.md) | GetIn scoping and the container API |
| [Lifecycle](documentation/en_US/lifecycle.md) | onInit, onReady, onClose |
| [Testing](documentation/en_US/testing.md) | Unit, widget, workers, fakes, isolation |
| [Migrating from GetX](documentation/en_US/migration_from_getx.md) | Step by step, with mapping tables |
| [For AI agents](documentation/en_US/agents.md) | Rules and templates for code-generating agents |

## License

MIT — see [LICENSE](LICENSE).
