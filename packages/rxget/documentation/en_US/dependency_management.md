# Dependency Management

rxget has a single, global, context-free container reached through `Get`, plus
`GetInWidget` / `GetIn` to tie a registration's lifetime to a widget subtree.

- [The two ways to register](#the-two-ways-to-register)
- [Scoped registration: GetInWidget and GetIn](#scoped-registration-getinwidget-and-getin)
  - [Lazy vs eager](#lazy-vs-eager)
  - [Several dependencies, and dependencies between them](#several-dependencies-and-dependencies-between-them)
  - [Ownership: shared scopes](#ownership-shared-scopes)
  - [Changing the dependencies](#changing-the-dependencies)
- [The container API](#the-container-api)
  - [Registering](#registering)
  - [Finding](#finding)
  - [Removing and replacing](#removing-and-replacing)
  - [Inspecting](#inspecting)
- [Tags](#tags)
- [permanent and fenix](#permanent-and-fenix)
- [SmartManagement](#smartmanagement)
- [App-wide services](#app-wide-services)
- [Async initialisation](#async-initialisation)
- [Choosing a registration](#choosing-a-registration)
- [Removed GetX APIs](#removed-getx-apis)

---

## The two ways to register

| Need                                        | Use                                   |
| ------------------------------------------- | ------------------------------------- |
| A controller for a screen or a subtree      | `GetInWidget` + `GetIn<T>(() => T())` |
| A service that lives as long as the app     | `Get.put(..., permanent: true)` in `main()` |
| Something created on first use, app-wide    | `Get.lazyPut(() => T())`              |
| A fresh instance on every lookup            | `Get.spawn(() => T())`                |

Lookups are always `Get.find<T>()` — no `BuildContext` needed, so it works in
widgets, controllers, services and tests alike.

## Scoped registration: GetInWidget and GetIn

```dart
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetInWidget(
      dependencies: [
        GetIn<ProfileController>(() => ProfileController()),
      ],
      child: const ProfileView(),
    );
  }
}

class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ProfileController>();
    return Obx(() => Text(controller.state.name));
  }
}
```

- `GetInWidget.initState` captures the `dependencies` list and calls
  `register()` on each `GetIn`, in list order.
- `GetInWidget.dispose` calls `dispose()` on exactly those captured `GetIn`s, in
  **reverse** order (a dependency is usually built from the ones before it, so
  it is closed first). Each releases its share; when the last share goes it runs
  `Get.delete<T>()` → the controller's `onClose()` → `state.onClose()` (see
  [Ownership](#ownership-shared-scopes)).
- Parent rebuilds are safe: the captured objects are what gets disposed, so the
  `GetIn(...)` objects created again in a rebuilt `build` method are ignored.
- `GetIn<T>(builder, {bool lazy = true, String? tag})`. The builder is a
  **factory**: it must create a new instance each time it is called.
- Write the type argument (`GetIn<ProfileController>(...)`) or rely on inference
  from the factory. `GetIn<dynamic>` asserts — it usually means a list was typed
  `List<GetIn>` instead of `List<GetInBase>`.

### Lazy vs eager

```dart
GetIn<ProfileController>(() => ProfileController());              // lazy (default)
GetIn<ProfileController>(() => ProfileController(), lazy: false); // eager
```

- **Lazy** registers with `Get.lazyPut`. The controller is built — and its
  `onInit` runs — on the first `Get.find`. If nothing ever finds it, it is
  never created.
- **Eager** registers with `Get.put`, building it (and running `onInit`)
  immediately in `initState`. Use it when the controller must start work (a
  fetch, a timer) before any widget asks for it.

### Several dependencies, and dependencies between them

```dart
GetInWidget(
  dependencies: [
    GetIn<AuthRepository>(() => AuthRepository(Get.find<HttpClient>())),
    GetIn<LoginController>(
      () => LoginController(Get.find<AuthRepository>()),
    ),
  ],
  child: const LoginView(),
)
```

Factories run lazily, so a later entry may `Get.find` an earlier one. The list
is typed `List<GetInBase>`, so entries of different types mix freely.

### Ownership: shared scopes

Scopes that ask for the same type and tag **share one instance**, which is
deleted when the **last** of them unmounts, in whatever order they leave.

```
Page 1 mounts         → registers ProfileController   (1 holder)
Page 1 pushed again   → joins the same instance        (2 holders)
first Page 1 removed  → still registered               (1 holder)
second Page 1 popped  → deleted, onClose() runs        (0 holders)
```

| When `register()` runs, `T` + tag is… | What happens |
| --- | --- |
| not registered | the `GetIn` registers it (`lazyPut`, or `put` with `lazy: false`) and holds the first share |
| registered by another scope (`GetInWidget` / `useGetIn`) | it joins that registration; the builder is not called |
| registered by `Get.put`, `Get.lazyPut` or a `GetBuilder`'s `init` | it uses the instance and **never** deletes it |

- A share left over after `Get.reset()`, `Get.delete` or `Get.replace` is
  ignored, so a scope can never delete an instance registered after it.
- One `GetIn` object may be registered more than once; each `register()` pairs
  with one `dispose()`.

To provide a *second* instance of the same type in a nested scope, use a
[tag](#tags).

### Changing the dependencies

Dependencies are registered once, when `GetInWidget` mounts. In debug builds,
rebuilding it with a **different** dependency list (a different type, tag or
`lazy` flag, or a different number of entries) fails an assertion:

```
GetInWidget.dependencies changed after the widget was mounted. ...
give the GetInWidget a new Key so it is recreated.
```

To swap what a subtree gets, give `GetInWidget` a new `Key`. The old scope
unmounts (closing what it registered) and a new one mounts:

```dart
GetInWidget(
  key: ValueKey(userId),
  dependencies: [GetIn<ProfileController>(() => ProfileController(userId))],
  child: const ProfileView(),
)
```

Rebuilding with an equivalent list — the same types, tags and `lazy` flags, as
you get when the parent's `build` runs again — is fine.

## The container API

All methods are on `Get` (an extension on `GetInterface`).

### Registering

```dart
S put<S>(S dependency, {String? tag, bool permanent = false});
```
Registers an already-built instance and returns it. Controllers are started
(`onInit`) immediately, because `put` calls `find`.
**If `S` (+ tag) is already registered, `put` keeps and returns the existing
instance** (and logs that the new one was ignored, in debug). Use `replace` to
swap one.

```dart
void lazyPut<S>(S Function() builder, {String? tag, bool? fenix, bool permanent = false});
```
Registers a factory; the instance is built on the first `find` and then reused.
A second `lazyPut` for the same key is ignored.

```dart
void spawn<S>(S Function() builder, {String? tag, bool permanent = true});
```
Registers a factory that builds a **new** instance on **every** `find`, starting
each controller's lifecycle. `permanent` defaults to `true` here, so removing
the factory takes `Get.delete<S>(force: true)`. Deleting a spawned type removes
the factory only — instances already handed out are not closed (not even by
`Get.reset`); whoever holds them owns them.

```dart
S putOrFind<S>(S Function() builder, {String? tag});
```
Returns the registered instance, or builds, registers and returns one.

### Finding

```dart
S find<S>({String? tag});        // throws if not registered
S? findOrNull<S>({String? tag}); // null if not registered
T call<T>();                     // Get<T>() — shorthand for Get.find<T>()
```

`find` throws an error explaining how to register `S` (`Get.put` /
`Get.lazyPut` / `GetInWidget`) when nothing is registered. A lazy registration is built on its first `find`.

### Removing and replacing

```dart
bool delete<S>({String? tag, bool force = false});
```
Runs `onDelete()` → `onClose()` on a lifecycle object and removes it. Returns
`false` (and logs) if it is not registered, or if it is `permanent` and `force`
is false. With `fenix`, the instance is dropped but the factory stays.

```dart
void deleteAll({bool force = false});
```
`delete` for every registration. `force: true` includes permanent ones.

```dart
void replace<P>(P child, {String? tag});
void lazyReplace<P>(P Function() builder, {String? tag, bool? fenix});
```
Delete (closing the old instance, even if it was `permanent`) and register a new
instance / factory. `replace` keeps the old registration's `permanent` flag and,
like `put`, starts the new controller immediately. `lazyReplace` registers a
non-permanent factory; `fenix` defaults to `true` when the old registration was
permanent.

```dart
void reload<S>({String? tag, bool force = false});
void reloadAll({bool force = false});
```
Drop the current instance but keep the registration, so the next `find` calls
the builder again. Permanent instances need `force: true`. `reload` closes the
instance (`onDelete()` → `onClose()`); `reloadAll` drops instances **without**
closing them. Only factory registrations (`lazyPut`, lazy `GetIn`) get a fresh
instance: the builder behind `put` returns the object it was given, so after
`reload` the next `find` returns that same, now closed, instance.

The string `key:` parameter on `delete` and `reload` is deprecated — identify
the registration with the type argument and `tag`.

```dart
void markAsDirty<S>({String? tag});
```
Lets the next `put`/`lazyPut` of the same key replace the existing registration
(non-permanent only).

```dart
bool resetInstance();
void reset(); // same thing
```
Calls `onClose()` on every lifecycle instance that was created — **including
permanent ones**, newest first — then empties the container. Instances handed
out by `spawn` are not tracked and are not closed. Intended for test
teardown (`tearDown(Get.reset)`) and for full app resets such as sign-out.
The `clearRouteBindings` parameter is deprecated and has no effect.

### Inspecting

```dart
bool isRegistered<S>({String? tag}); // a registration exists
bool isPrepared<S>({String? tag});   // registered lazily and not built yet
InstanceInfo getInstanceInfo<S>({String? tag});
// InstanceInfo(isPermanent, isSingleton, isRegistered, isPrepared, isInit)
```

## Tags

Registrations are keyed by the `(Type, tag)` pair, so the same type can be
registered more than once under different tags (and a tag can never collide
with another type's name):

```dart
GetInWidget(
  dependencies: [
    GetIn<ChatController>(() => ChatController('general'), tag: 'general'),
    GetIn<ChatController>(() => ChatController('random'), tag: 'random'),
  ],
  child: const ChatTabs(),
)

final general = Get.find<ChatController>(tag: 'general');
GetBuilder<ChatController>(tag: 'random', builder: (c) => ...);
```

Typical uses: one controller per list item or tab (`tag: item.id`), or a nested
scope that needs its own instance of a type its parent also provides.

## permanent and fenix

- `permanent: true` — `delete` refuses to remove it unless `force: true`.
  Use for app-wide services only.
- `fenix: true` (lazyPut) — after `delete`, the factory stays registered and the
  next `find` builds a new instance. `fenix` defaults to
  `Get.smartManagement == SmartManagement.keepFactory`.

## SmartManagement

```dart
Get.smartManagement = SmartManagement.full; // default
```

In rxget, `SmartManagement` has a single effect: when it is `keepFactory`,
`lazyPut` defaults `fenix` to `true`. There is no route-driven automatic
disposal — lifetimes come from `GetInWidget` or explicit `delete` calls.

## App-wide services

Register in `main()` before `runApp`:

```dart
void main() {
  Get.put<HttpClient>(HttpClient(), permanent: true);
  Get.lazyPut<AnalyticsService>(() => AnalyticsService(), fenix: true);
  runApp(const App());
}
```

Depend on abstractions so tests can swap implementations:

```dart
Get.put<AuthRepository>(HttpAuthRepository(Get.find()), permanent: true);
```

## Async initialisation

There is no `Get.putAsync`. Await the work, then register the result:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  Get.put<SharedPreferences>(prefs, permanent: true);
  runApp(const App());
}
```

For per-screen async setup, start it in the controller's `onInit` and expose a
`loading` flag (see [state_management.md](state_management.md#loading-and-error-state)).

## Choosing a registration

| Question                                              | Answer |
| ----------------------------------------------------- | ------ |
| Belongs to one screen/subtree?                        | `GetInWidget` + `GetIn` |
| Must exist before any widget asks for it?             | `GetIn(..., lazy: false)` or `Get.put` |
| Lives for the whole app?                              | `Get.put(..., permanent: true)` in `main()` |
| Expensive and maybe never used?                       | `Get.lazyPut` / lazy `GetIn` |
| Should come back after being deleted?                 | `Get.lazyPut(..., fenix: true)` |
| Needs a new instance per lookup?                      | `Get.spawn` |
| Several instances of one type at once?                | tags |
| Swap an implementation (tests, feature flags)?        | `Get.replace` / `Get.lazyReplace` |

## Removed GetX APIs

| GetX                         | rxget                                                    |
| ---------------------------- | -------------------------------------------------------- |
| `Bindings`, `BindingsBuilder`| `GetInWidget(dependencies: [...])`                       |
| `GetPage(binding: ...)`      | wrap the route's page in `GetInWidget`                   |
| `Get.putAsync`               | `await` the value, then `Get.put`                        |
| `Get.create`                 | `Get.spawn`                                              |
| `Get.find` in `GetView`      | `Get.find` in a plain `StatelessWidget`                  |
| route-based `SmartManagement`| `GetInWidget` scoping                                    |

---

See also: [Lifecycle](lifecycle.md) · [Widgets](widgets.md) · [Testing](testing.md)
