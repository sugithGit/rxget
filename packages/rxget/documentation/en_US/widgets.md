# Widgets

rxget has four widgets. Each does one job.

| Widget        | Rebuilds? | Triggered by                      | Use for |
| ------------- | --------- | --------------------------------- | ------- |
| `Obx`         | yes       | `Rx` values read in its builder   | Showing reactive values |
| `Obl`         | no        | `Rx` values read in its effect    | Side effects: snackbars, navigation, dialogs, focus |
| `GetBuilder`  | yes       | the controller calling `update()` | Showing plain fields; grouped/coarse rebuilds |
| `GetInWidget` | no        | —                                 | Scoping dependency lifetimes to a subtree |

- [Obx](#obx)
- [Obl](#obl)
- [GetBuilder](#getbuilder)
- [GetInWidget](#getinwidget)
- [Resolving a controller in a widget](#resolving-a-controller-in-a-widget)
- [ObxError](#obxerror)
- [Choosing](#choosing)

---

## Obx

```dart
Obx(() => Text('${controller.state.count}'))
```

- Every reactive value read **while the builder runs** becomes a dependency —
  directly (`rx.value`) or through getters (`state.count`).
- When any dependency changes, the `Obx` is marked dirty immediately (like
  `setState`) and rebuilds once on the next frame, however many values changed.
  A change during another widget's build is deferred to the end of that frame.
  In widget tests, one `await tester.pump()` shows the new UI.
- Read a value without subscribing with `rx.untrackedValue`.
- Dependencies are re-collected on every build. A value no longer read (e.g.
  behind an `if`) is unsubscribed and released.
- On unmount, all subscriptions are dropped.

Keep the scope small — wrap the widget that shows the value, not the page:

```dart
// Good: only the Text rebuilds
Column(children: [
  const Header(),
  Obx(() => Text('${c.state.count}')),
]);

// Wasteful: the whole column rebuilds on every change
Obx(() => Column(children: [
  const Header(),
  Text('${c.state.count}'),
]));
```

Reads only count if they happen **synchronously inside the builder**. A value
read in a nested `builder:` callback (e.g. `ListView.builder`'s `itemBuilder`)
runs later, outside the `Obx` — wrap the item in its own `Obx`, or read the
value (e.g. `length`) in the outer builder.

```dart
Obx(() => ListView.builder(
  itemCount: c.state.items.length,                  // registered
  itemBuilder: (_, i) => Text(c.state.items[i]),    // runs later, not registered
));
```

Nested `Obx` widgets are independent: each tracks only what its own builder
reads.

## Obl

```dart
Obl(
  () {
    final error = controller.state.error;   // read → registered
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  },
  child: const CheckoutForm(),
)
```

- Runs the effect once during build (to register reads), then **again whenever a
  value it read changes** — not synchronously inside the write but in a
  microtask after it, coalesced, without rebuilding `child`. In widget tests
  it has run by the next `await tester.pump()`.
- The effect takes no arguments. Use the `context` of the enclosing `build`.
- Errors thrown by the effect are reported via `FlutterError.reportError` and
  rethrown.
- The effect must read at least one reactive value, or it throws `ObxError`.

Because the effect also runs on the initial build, guard one-shot actions with
state (e.g. clear the error in the controller after showing it, or compare with
the last value you acted on).

`Obl` replaces `Get.snackbar`, `Get.dialog` and `Get.to` from controllers: the
controller sets state, the tree reacts.

## GetBuilder

```dart
GetBuilder<ProfileController>(
  builder: (c) => Text(c.state.isEditing ? 'Editing' : 'Viewing'),
)
```

Rebuilds when the controller calls `update()`. `T` must be a `GetxController`.

| Parameter     | Default | Meaning |
| ------------- | ------- | ------- |
| `builder`     | —       | `Widget Function(T controller)` |
| `id`          | `null`  | Only rebuild on `update([id])` — see below |
| `tag`         | `null`  | Which tagged instance to use |
| `init`        | `null`  | An instance to register if `T` is not registered yet |
| `global`      | `true`  | Use the global container (`false` keeps `init` local to this widget) |
| `autoRemove`  | `true`  | Delete the controller on unmount **if this GetBuilder created it** |
| `assignId`    | `false` | Delete on unmount even if it did not create it (with `autoRemove`) |
| `filter`      | `null`  | `Object Function(T)`: rebuild only when this value changes |
| `initState`, `dispose`, `didChangeDependencies`, `didUpdateWidget` | `null` | Element lifecycle callbacks |

Update targeting:

```dart
update();              // GetBuilders without an id
update(['header']);    // GetBuilder(id: 'header') only
update(['a', 'b']);    // both ids
update(null, false);   // skipped (condition)
```

A `GetBuilder` with an `id` listens to that id only; a `GetBuilder` without an
`id` listens to plain `update()` calls.

`filter` avoids rebuilding when the part you show did not change:

```dart
GetBuilder<CartController>(
  filter: (c) => c.state.itemCount,
  builder: (c) => Badge(count: c.state.itemCount),
)
```

> **Careful with lazy scopes.** If a `GetBuilder` is the **first** thing to
> resolve a lazily registered controller (a lazy `GetIn` that nobody has found
> yet), it treats itself as the creator and — with the default
> `autoRemove: true` — deletes the controller when the `GetBuilder` unmounts,
> even though the `GetInWidget` is still alive. When a `GetInWidget` owns the
> lifetime, pass `autoRemove: false`, use `GetIn(..., lazy: false)`, or resolve
> the controller with `Get.find` before the `GetBuilder` builds.

Combining both update styles:

```dart
GetBuilder<FormController>(
  builder: (c) => Column(children: [
    Text(c.state.isDirty ? 'Unsaved' : 'Saved'),  // update()
    Obx(() => Text(c.state.email)),               // Rx
  ]),
)
```

## GetInWidget

```dart
GetInWidget(
  dependencies: [
    GetIn<ProfileController>(() => ProfileController()),
    GetIn<AvatarController>(() => AvatarController(), lazy: false),
  ],
  child: const ProfileView(),
)
```

Registers each `GetIn` once in `initState`, deletes the ones it registered in
`dispose` (in reverse order), and returns `child`. Parent rebuilds are safe;
changing the dependency list of a mounted `GetInWidget` asserts in debug —
give it a new `Key` instead. Full details — lazy vs eager, ownership, tags,
swapping dependencies — are in
[dependency_management.md](dependency_management.md#scoped-registration-getinwidget-and-getin).

## Resolving a controller in a widget

There is no `GetView`. `Get.find` needs no context, so a plain widget does it:

```dart
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<ProfileController>();
    return Obx(() => Text(c.state.name));
  }
}
```

Resolve in `build`, not in a field initializer or constructor — the
`GetInWidget` above may not have registered the controller yet when the widget
object is created.

## ObxError

```
[Get] the improper use of a GetX has been detected.
You should only use GetX or Obx for the specific widget that will be updated. ...
```

Thrown when an `Obx` builder or `Obl` effect completes without reading any
reactive value. Common causes:

- The value was read **outside** the builder and captured:
  ```dart
  final count = c.state.count;          // read here...
  return Obx(() => Text('$count'));     // ...not here → ObxError
  ```
- The read happens in a callback that runs later (`itemBuilder`, `onPressed`).
- The getter returns a plain field, not an `Rx` (use `GetBuilder` for those).
- A branch returned early before reading anything.

## Choosing

| Situation                                                   | Widget |
| ----------------------------------------------------------- | ------ |
| Show one or a few reactive values                           | `Obx` around the smallest widget that shows them |
| Show plain fields changed together                          | `GetBuilder` (+ `id` to target sections) |
| Show a snackbar/dialog/navigate when state changes          | `Obl` |
| Give a screen its controller(s), disposed with the screen   | `GetInWidget` |
| Local, widget-only UI state (a hover flag)                  | `StatefulWidget` + `setState` |

---

See also: [State management](state_management.md) · [Workers](workers.md)
