# The rxget Philosophy

rxget is a fork of [GetX](https://pub.dev/packages/get) that keeps **two** things —
reactive state and dependency injection — and removes everything else. It is a
library you call, not a framework you live inside.

That alone would only make it smaller. What makes it different is that rxget
also takes away some of GetX's *freedoms*. Every constraint below exists
because the unconstrained version produced a class of bug that was hard to find
in a large app.

- [1. State is owned, never free-floating](#1-state-is-owned-never-free-floating)
- [2. Reactivity is an implementation detail](#2-reactivity-is-an-implementation-detail)
- [3. Disposal is structural, not remembered](#3-disposal-is-structural-not-remembered)
- [4. Lifetime follows the widget tree](#4-lifetime-follows-the-widget-tree)
- [5. A library, not a framework](#5-a-library-not-a-framework)
- [6. Rules are enforced by tooling, not by style guides](#6-rules-are-enforced-by-tooling-not-by-style-guides)
- [7. Errors should point at your code](#7-errors-should-point-at-your-code)
- [What you give up](#what-you-give-up)

---

## 1. State is owned, never free-floating

In GetX a reactive variable can live anywhere: a controller field, a global, a
local inside a widget. Nothing says who is responsible for closing it, and
nothing stops a widget from writing to it.

In rxget every reactive variable lives inside a `GetxState` subclass, and that
class must be **private** to the controller's library. The controller owns the
state object; the state object owns its variables; disposal follows ownership.

```dart
// counter_controller.dart
class _CounterState extends GetxState {
  final _count = 0.obs;              // private, owned by this state

  int get count => _count.value;     // the view sees a plain int

  @override
  void onClose() => _count.close();  // ownership implies disposal
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++; // the controller is the only writer
}
```

The privacy is not a convention. `GetxController`'s constructor asserts it:

```dart
assert(
  T.toString().startsWith('_'),
  'State class for $runtimeType must be private (start with "_")',
);
```

Because the state class is private, a view in another file cannot construct it,
and because the `Rx` fields are private, it cannot write them. The only way to
change state is to call a controller method — which is exactly the property
that makes state changes traceable.

## 2. Reactivity is an implementation detail

A view should not care whether `count` is backed by an `RxInt`, a plain field,
or a value computed from two other variables. In rxget the state class exposes
**plain getters** and keeps the `Rx` objects private:

```dart
Obx(() => Text('${controller.state.count}'));        // GOOD — reads an int
Obx(() => Text('${controller.state._count.value}')); // impossible from a view file
```

Reading `state.count` inside `Obx` still registers the dependency, because the
getter reads `_count.value` underneath. You can later change how `count` is
produced without touching a single widget.

## 3. Disposal is structural, not remembered

The most common GetX production bug is a reactive variable that is never
closed, or a controller deleted while something is still observing it. rxget
attacks it from several directions:

- `GetxState.onClose()` is **abstract**. You cannot write a state class without
  deciding what it closes.
- `GetxController.onClose()` calls `state.onClose()` for you. Deleting the
  controller closes its state.
- `GetInWidget` deletes the controllers it registered when it leaves the tree.
- `rxget_generator` writes `onClose()` for you, so it can never fall out of
  date with the field list.
- In debug builds, touching a closed variable produces an error that names
  **where it was declared and where it was closed**.

## 4. Lifetime follows the widget tree

GetX ties lifetimes to routes through `Bindings` and `SmartManagement`. rxget
has no router, so it ties lifetimes to something every Flutter app already has:
the widget tree.

```dart
GetInWidget(
  dependencies: [GetIn<ProfileController>(() => ProfileController())],
  child: const ProfileView(),
)
```

The controller exists while that subtree exists. When the subtree goes, the
controller's `onClose()` runs and its state is closed. No route names, no
binding classes, no global cleanup.

Scopes also **share ownership**: if two scopes ask for `ProfileController`
(the same screen pushed twice, say), they get one instance, and it is deleted
only when the last of them unmounts. A scope never deletes something
registered with `Get.put`.

## 5. A library, not a framework

rxget does not own your `MaterialApp`, your navigation, your HTTP client, your
dialogs or your translations. Use `go_router` or `Navigator`, `dio` or `http`,
`ScaffoldMessenger`, `intl` or `slang` — whatever your team already knows.
The package depends on nothing but the Flutter SDK.

The widget surface is four widgets:

| Widget        | Job                                                      |
| ------------- | -------------------------------------------------------- |
| `Obx`         | Rebuild when the reactive values it reads change         |
| `Obl`         | Run a side effect when reactive values change (no rebuild) |
| `GetBuilder`  | Rebuild when the controller calls `update()`             |
| `GetInWidget` | Scope dependency lifetimes to a subtree                  |

## 6. Rules are enforced by tooling, not by style guides

| Rule                                         | Enforced by                                  |
| -------------------------------------------- | -------------------------------------------- |
| A state class must be private                | runtime assertion + `getx_state_must_be_private` lint (with quick fix) |
| `Rx` fields inside a state must be private   | `avoid_public_rx_declaration` lint (with quick fix) |
| `Rx` fields belong in a `GetxState`          | `avoid_rx_outside_getx_state` lint           |
| Every `Rx` is closed in `onClose()`          | abstract `onClose()` + `rxget_generator`     |
| An `Obx` must read something reactive        | `ObxError` at build time                     |

A paragraph in a wiki gets forgotten; a red squiggle does not.

The same idea goes one step further: **avoid writing by hand what a tool can
write for you.** State classes are generated from a `@getxState` schema rather
than typed out, so private fields, getters and `onClose()` are correct by
construction. This applies to developers and AI agents alike; hand-written
state is kept for the rare case the generator cannot express (a custom `Rx`
subtype, a `debugLabel`), with a comment explaining why.

## 7. Errors should point at your code

A "used after close" error that only says *"A RxInt was used after being
disposed"* is useless in a 200-file app. rxget records, in debug builds only,
the stack trace where each reactive object was created and where it was
closed, and prints both — trimmed to your own frames:

```
The RxInt "CounterState.count" was used after being closed.
The RxInt was declared at:
  _CounterState.<init> (package:app/counter_controller.dart:4:22)
and closed at:
  _CounterState.onClose (package:app/counter_controller.dart:9:12)
```

Give a variable a name with `debugLabel`:

```dart
final _count = 0.obs..debugLabel = 'CounterState.count';
```

and tune or disable the tracking with `RxLifecycleDebug`:

```dart
RxLifecycleDebug.captureStackTraces = false; // e.g. for a debug-mode benchmark
RxLifecycleDebug.stackFrameCount = 12;
```

Profile and release builds never capture these traces.

## What you give up

Honesty matters more than a feature table:

- **More ceremony than GetX.** A state class, private fields and getters. The
  generator removes most of it.
- **No routing, dialogs or snackbars from controllers.** Surface events as state
  and act on them in the tree (see `Obl`).
- **A global container.** Tests share one registry and must clean it up between
  tests (see [testing.md](testing.md)).
- **Cannot coexist with `get` in the same file** — both export `Get`, `Obx` and
  `GetxController`.

If those trade-offs fit your team, rxget gives you GetX's speed of writing with
code that stays auditable at fifty screens.

---

Next: [State management](state_management.md) · [Migrating from GetX](migration_from_getx.md)
