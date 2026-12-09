# State Management

rxget has two ways to update the UI, and they live happily in the same
controller:

- **Reactive** — `Rx` values (`.obs`) read inside `Obx`. A widget rebuilds when a
  value it read changes. Fine-grained and automatic.
- **Manual** — plain fields changed in the controller, followed by `update()`,
  shown with `GetBuilder`. Coarse-grained and explicit.

Both use the same shape: a private `GetxState` owned by a `GetxController`.

- [The three-layer rule](#the-three-layer-rule)
- [GetxState](#getxstate)
- [GetxController](#getxcontroller)
- [Services](#services)
- [Reactive types](#reactive-types)
  - [Creating reactive values](#creating-reactive-values)
  - [Reading and writing](#reading-and-writing)
  - [When a change notifies](#when-a-change-notifies)
  - [Objects and models](#objects-and-models)
  - [Lists, maps and sets](#lists-maps-and-sets)
  - [Type-specific helpers](#type-specific-helpers)
  - [Streams](#streams)
  - [Closing](#closing)
- [Manual updates with update()](#manual-updates-with-update)
- [Mixing reactive and manual state](#mixing-reactive-and-manual-state)
- [Derived values](#derived-values)
- [Loading and error state](#loading-and-error-state)
- [Talking to other controllers and services](#talking-to-other-controllers-and-services)
- [Debugging](#debugging)

---

## The three-layer rule

```
 _XState (private)   ──owns──▶  Rx fields, plain fields, getters, onClose()
        ▲
        │ owned by
 XController         ──only writer──▶ methods that change state
        ▲
        │ found by Get.find / GetBuilder
 Widgets             ──read only──▶  controller.state.<getter>, call controller methods
```

1. **State** holds data. It is private, its `Rx` fields are private, it exposes
   plain getters, and it closes what it owns.
2. **Controller** holds logic. It is the only code that writes state.
3. **Widgets** read getters and call controller methods. They never see an `Rx`.

State and controller live in the **same library** (one file, or a file plus a
`part`), because Dart privacy is per library — that is what lets the controller
write `state._count` while a view file cannot.

## GetxState

> **Rule: generate state, don't hand-write it.** In application code, write a
> `@getxState` schema and let `rxget_generator` produce the class described in
> this section (see [the generator](../../../rxget_generator/README.md)). The
> hand-written form below is what the generator emits. Read it to understand the
> model, and write it yourself only for what the generator cannot express.
>
> **Why:** rxget avoids GetX's leaks only if every `Rx` is closed. The compiler
> checks that `onClose()` exists, not what it closes, and no lint rule checks
> its body — so a hand-written state that misses one field leaks it exactly as
> GetX would. A generated `onClose()` is derived from the field list and cannot
> miss one. Pair the generator with the `rxget_lint` plugin, which flags `Rx`
> fields declared outside a `GetxState`.

The schema you write:

```dart
@getxState
class ProfileState {
  ProfileState({this.name = '', this.age = 0, this.isEditing = false});
  String name;        // → final Rx<String> _name   + getter/setter, closed
  int age;            // → final Rx<int> _age       + getter/setter, closed
  String? avatarUrl;  // → final Rxn<String> _avatarUrl,              closed
  @update
  bool isEditing;     // → plain field
}
```

`List`, `Map` and `Set` fields become `RxList`/`RxMap`/`RxSet`. A `const`
default (`this.tags = const []`) makes the collection unmodifiable, so replace
it rather than mutate it — see the generator's notes.

A `GetxState` — generated or, for an exception, hand-written — has this shape:

```dart
abstract class GetxState {
  void onClose();
}
```

A state class extends `GetxState`, is private (`_` prefix), and implements
`onClose()` to close every `Rx` it declares.

```dart
class _ProfileState extends GetxState {
  // Reactive fields: private.
  final _name = ''.obs;
  final _age = 0.obs;
  final _tags = <String>[].obs;
  final _avatarUrl = Rxn<String>();

  // Plain field: shown via GetBuilder + update().
  bool isEditing = false;

  // Public, read-only surface for the view.
  String get name => _name.value;
  int get age => _age.value;
  List<String> get tags => _tags;
  String? get avatarUrl => _avatarUrl.value;

  @override
  void onClose() {
    _name.close();
    _age.close();
    _tags.close();
    _avatarUrl.close();
  }
}
```

A state class with nothing to close still implements `onClose()` with an empty
body — the emptiness is then a decision, not an oversight.

> Don't write this by hand. [`rxget_generator`](../../../rxget_generator/README.md)
> produces the private class, getters, setters and `onClose()` from the schema,
> and regenerates `onClose()` whenever you add a field. A hand-written state is
> only for what the generator cannot express, with a comment saying why.

## GetxController

```dart
abstract class GetxController<T extends GetxState> extends ListNotifier
    with GetLifeCycleMixin
```

- Generic over its state type, which **must be private** (asserted in debug).
- Overrides `state` with a **single** instance — `final state = _XState();`.
- Its `onClose()` calls `state.onClose()` automatically. If you override
  `onClose()`, call `super.onClose()`.
- Has the lifecycle `onInit` → `onReady` → `onClose` (see [lifecycle.md](lifecycle.md)).
- Has `update([ids, condition])` for manual rebuilds.

```dart
class ProfileController extends GetxController<_ProfileState> {
  ProfileController(this._api);
  final ProfileApi _api;

  @override
  final state = _ProfileState();

  void rename(String value) => state._name.value = value;
  void birthday() => state._age.value++;
  void addTag(String tag) => state._tags.add(tag);

  void toggleEditing() {
    state.isEditing = !state.isEditing;
    update(); // rebuilds GetBuilder<ProfileController>
  }

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    final user = await _api.fetch();
    state._name.value = user.name;
    state._age.value = user.age;
  }
}
```

> **Never** write `_ProfileState get state => _ProfileState();`. A getter
> builds a new state on every access: writes go to a throwaway object, the UI
> never changes, and `onClose()` closes a fresh state instead of the real one.
> Use `final state = _ProfileState();` or initialise it in the constructor.

State that needs constructor arguments:

```dart
class CounterController extends GetxController<_CounterState> {
  CounterController({int initial = 0}) : state = _CounterState(initial);

  @override
  final _CounterState state;
}
```

## Services

`GetxController<_State>` is the only controller base class. A service that
needs `onInit`/`onClose` — a socket wrapper, a repository holding a
subscription — is a controller too; its state holds whatever status it exposes:

```dart
class _SocketState extends GetxState {
  final _connected = false.obs;
  bool get connected => _connected.value;

  @override
  void onClose() => _connected.close();
}

class SocketService extends GetxController<_SocketState> {
  @override
  final state = _SocketState();

  @override
  void onInit() {
    super.onInit();
    // connect, then:
    state._connected.value = true;
  }
}
```

A service with no lifecycle is a plain Dart class.

## Reactive types

### Creating reactive values

| Expression                      | Type                  |
| ------------------------------- | --------------------- |
| `0.obs`                         | `RxInt`               |
| `0.0.obs`                       | `RxDouble`            |
| `'a'.obs`                       | `RxString`            |
| `true.obs`                      | `RxBool`              |
| `<int>[].obs`                   | `RxList<int>`         |
| `<String, int>{}.obs`           | `RxMap<String, int>`  |
| `<int>{}.obs`                   | `RxSet<int>`          |
| `User().obs`                    | `Rx<User>`            |
| `Rx<User>(user)`                | `Rx<User>`            |
| `Rxn<User>()`                   | `Rxn<User>` (an `Rx<User?>`), starts `null` |
| `RxnInt()`, `RxnString()`, `RxnBool()`, `RxnDouble()`, `RxnNum()` | nullable variants |
| `RxNum(0)`                      | `RxNum` (an `Rx<num>`) |

> `RxList()`, `RxMap()` and `RxSet()` with no argument wrap a **const, unmodifiable**
> collection — calling `add` on them throws `UnsupportedError`. Start from a
> literal (`<int>[].obs`) or pass a growable collection (`RxList<int>([])`).
> The same applies when a reactive collection was created from a `const` default
> (as the generator does for `List<T> items = const []`): replace the whole value
> (`_items.value = [..._items, x]`) instead of mutating it in place.

### Reading and writing

```dart
final count = 0.obs;

count.value;        // read (registers a dependency inside Obx/Obl)
count.value = 5;    // write
count.value++;      // read-modify-write
count(7);           // call syntax: sets when the argument is non-null, returns the value
count();            // call syntax: read
count.string;       // value.toString()
```

`RxInt`, `RxDouble` and `RxNum` (and their `Rxn…` variants) also support
`count + 1` / `count - 1`, which write to the same object. Prefer `.value++` — it is unambiguous, and a `final _count` field
cannot be reassigned by `_count++`.

### When a change notifies

Setting `value` notifies listeners **only if the new value is different**
(`==`) from the old one. Writing the same value is free.

```dart
count.value = 5;
count.value = 5; // no rebuild
```

To notify regardless of equality:

```dart
count.trigger(5); // set and always notify
count.refresh();  // notify with the current value
```

A write marks every observing `Obx` dirty immediately (like `setState`);
Flutter rebuilds each one once on the next frame, however many values changed. A write that happens while another widget is building is
deferred to the end of that frame instead of throwing.

To read a value **without** subscribing the widget that is building — for
example inside an `Obx` builder where that value should not trigger rebuilds —
use `untrackedValue`:

```dart
// In a state class: read inside Obx without making the Obx depend on it.
int get initialCount => _initialCount.untrackedValue;
```

### Objects and models

Setting `value` compares with `==`, so assigning the same (mutated) object does
not notify. Use `update` or `trigger`, which **always** notify:

```dart
final _user = User(name: 'a').obs;

// Mutate in place and notify:
_user.update((u) => u!..name = 'b');

// Or with immutable models, assign a new object:
_user.value = _user.value.copyWith(name: 'b');
```

`update(fn)` stores `fn(currentValue)` and notifies every listener (`Obx`,
`Obl`, workers, streams) even if the result is the same object.
`trigger(v)` sets `v` and notifies even when `v` equals the current value.

### Lists, maps and sets

`RxList`, `RxMap` and `RxSet` implement `List`, `Map` and `Set`. Every mutating
operation (`add`, `addAll`, `insert`, `remove`, `removeWhere`, `retainWhere`,
`sort`, `clear`, `[]=`, `length =`, …) notifies. `RxSet.add` and `RxSet.remove`
notify only when the set actually changed.

```dart
final _items = <String>[].obs;

_items.add('a');
_items.addAll(['b', 'c']);
_items.removeWhere((e) => e == 'b');
_items[0] = 'z';
_items.assignAll(['x', 'y']);  // replace contents
_items.assign('only');         // replace with one item
_items.value = ['new', 'list'];// replace the list object

final _scores = <String, int>{}.obs;
_scores['ann'] = 3;
_scores.remove('ann');
_scores.assignAll({'bob': 1});
```

Exposing a collection to the view: return the `RxList` typed as `List<T>`, or a
copy. Reading `length`, iterating, or indexing inside `Obx` registers the
dependency.

```dart
List<String> get items => _items;                       // live view, read-only by convention
List<String> get itemsSnapshot => List.unmodifiable(_items); // defensive copy
```

Conditional helpers on plain lists/maps/sets: `addIf(condition, item)`,
`addAllIf(condition, items)`, `addNonNull(item)` (lists).

### Type-specific helpers

- `RxBool`: `toggle()`, `isTrue`, `isFalse`, `&`, `|`, `^`.
- `RxInt`/`RxDouble`/`RxNum`: arithmetic and comparison operators, `abs()`,
  `round()`, `clamp()`, `isNegative`, … forwarded to `value`.
- `RxString`: `isEmpty`, `isNotEmpty`, `contains`, `startsWith`, `toUpperCase`,
  `trim`, `split`, … forwarded to `value`; implements `Comparable` and `Pattern`.
- All: `toJson()` (JSON-native values — numbers, strings, bools, `null`, lists,
  maps — as they are; any other value through its own `toJson()`, or an
  `UnsupportedError` if it has none), `toString()`.

### Streams

Every reactive value can be consumed as a broadcast stream:

```dart
final sub = count.listen((v) => print(v));     // StreamSubscription<int>
count.listenAndPump((v) => print(v));          // also emits the current value now
count.stream.map((v) => v * 2);
count.bindStream(someStream);                  // write every event into count;
                                               // cancelled when count is closed
```

Stream delivery (`listen`, `stream`, `listenAndPump`) is **asynchronous** — a
later microtask. For reacting to changes inside a controller, use
[workers](workers.md) (`ever`, `once`, `everAll`), which are asynchronous in
the same way and return a disposable `Worker`.

### Closing

```dart
count.close();
```

- Closes the stream and releases listeners.
- Writes after `close()` are silently ignored.
- Observing a closed value from `Obx`, or closing it twice, throws in debug with
  the declaration and close locations.
- Use `count.isDisposed` to guard code that may run after disposal.

Inside rxget code, the owning `GetxState.onClose()` is the one place values are
closed.

## Manual updates with update()

For fields that are not `Rx`, change them and call `update()`:

```dart
void toggleEditing() {
  state.isEditing = !state.isEditing;
  update();               // every GetBuilder<ProfileController>
}

void saveSection() {
  update(['header']);     // only GetBuilder(id: 'header')
}

void maybe(bool changed) {
  update(null, changed);  // skipped when changed == false
}
```

```dart
GetBuilder<ProfileController>(
  id: 'header',
  builder: (c) => Text(c.state.isEditing ? 'Editing' : c.state.name),
)
```

`update()` is synchronous: the `GetBuilder` is marked dirty immediately and
rebuilds on the next frame (one `await tester.pump()` in tests). Calling it
while another widget is building is safe — the rebuild is deferred to the end of
that frame. After the controller is closed, `update()` does nothing.

## Mixing reactive and manual state

Use `Rx` + `Obx` for values that change independently and often (a counter, a
search query, a selected tab). Use plain fields + `update()` + `GetBuilder` for
values that change together and are shown together (a form's dirty/editing
flags). Both in one controller is normal. An `Obx` can sit inside a
`GetBuilder`'s builder to get both.

## Derived values

Compute derived values in getters. With generated state (the default), put
them in an extension on the generated class, in the controller's library.
Getters in the schema are ignored by the generator:

```dart
extension CartDerived on _CartState {
  double get subtotal => items.fold(0, (s, i) => s + i.price);
  double get total => subtotal * (1 - discount);
}
```

The hand-written equivalent puts them on the state itself. Either way, reading
them inside `Obx` registers every `Rx` they touch:

```dart
class _CartState extends GetxState {
  final _items = <Item>[].obs;
  final _discount = 0.0.obs;

  List<Item> get items => _items;
  double get subtotal => _items.fold(0, (s, i) => s + i.price);
  double get total => subtotal * (1 - _discount.value);
  bool get isEmpty => _items.isEmpty;

  @override
  void onClose() {
    _items.close();
    _discount.close();
  }
}

Obx(() => Text(controller.state.total.toStringAsFixed(2)));
```

Getters re-run on every rebuild. For expensive derivations, store the result
in its own `Rx` and recompute it with a [worker](workers.md).

## Loading and error state

rxget has no `StateMixin`/`GetStatus` union. Ordinary fields say the same
thing:

```dart
class _UsersState extends GetxState {
  final _users = <User>[].obs;
  final _loading = false.obs;
  final _error = Rxn<String>();

  List<User> get users => _users;
  bool get loading => _loading.value;
  String? get error => _error.value;

  @override
  void onClose() {
    _users.close();
    _loading.close();
    _error.close();
  }
}

class UsersController extends GetxController<_UsersState> {
  UsersController(this._repo);
  final UsersRepository _repo;

  @override
  final state = _UsersState();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    state._loading.value = true;
    state._error.value = null;
    try {
      state._users.assignAll(await _repo.fetchAll());
    } catch (e) {
      state._error.value = '$e';
    } finally {
      if (!isClosed) state._loading.value = false;
    }
  }
}
```

```dart
Obx(() {
  final s = controller.state;
  if (s.loading) return const CircularProgressIndicator();
  if (s.error != null) return Text(s.error!);
  return UsersList(users: s.users);
});
```

Check `isClosed` after an `await` if the controller may have been disposed
while the request was in flight (writes to closed values are ignored, but other
side effects may not be).

## Talking to other controllers and services

Inject collaborators through the constructor and resolve them at registration:

```dart
GetInWidget(
  dependencies: [
    GetIn<CartController>(() => CartController()),
    GetIn<CheckoutController>(
      () => CheckoutController(Get.find<CartController>()),
    ),
  ],
  child: const CheckoutView(),
)
```

A controller may read another controller's state getters, and call its
methods; it never writes another controller's state (it cannot — the state is
private to that library).

## Debugging

- `Get.isLogEnable` (default: `kDebugMode`) and `Get.log` control the container
  log (`Instance "X" has been initialized`, `"X" deleted from memory`, …).
  Replace `Get.log` with your own `LogWriterCallback` to route it.
- `debugLabel` names a reactive value in error messages:
  `final _count = 0.obs..debugLabel = 'Cart.count';`
- `RxLifecycleDebug.captureStackTraces` / `stackFrameCount` tune the
  "used after close" diagnostics (debug builds only).
- A `GetBuilder` rebuilds only on `update()`; it does not track `Rx` reads in
  its builder — wrap those in an `Obx`.
- `ObxError` means an `Obx` (or `Obl`) ran without reading any reactive value —
  see [widgets.md](widgets.md#obxerror).

---

See also: [Widgets](widgets.md) · [Workers](workers.md) · [Lifecycle](lifecycle.md) · [Dependency management](dependency_management.md)
