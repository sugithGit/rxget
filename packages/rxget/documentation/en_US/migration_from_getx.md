# Migrating from GetX

rxget is a fork of GetX, so the parts you use most — `.obs`, `Obx`,
`GetBuilder`, `Get.put`/`Get.find`, workers, `onInit`/`onClose` — carry over
almost unchanged. What changes is **where state lives** and **what rxget no
longer does for you**.

- [Why migrate](#why-migrate)
- [What it costs](#what-it-costs)
- [Before you start: inventory](#before-you-start-inventory)
- [Step 1 — replace routing](#step-1--replace-routing)
- [Step 2 — replace Bindings](#step-2--replace-bindings)
- [Step 3 — replace context-free UI](#step-3--replace-context-free-ui)
- [Step 4 — replace GetConnect, translations, themes and utils](#step-4--replace-getconnect-translations-themes-and-utils)
- [Step 5 — switch the dependency](#step-5--switch-the-dependency)
- [Step 6 — port the controllers](#step-6--port-the-controllers)
- [Step 7 — fix the views](#step-7--fix-the-views)
- [Step 8 — scope the dependencies](#step-8--scope-the-dependencies)
- [Step 9 — port the tests](#step-9--port-the-tests)
- [Step 10 — turn on the lints](#step-10--turn-on-the-lints)
- [API mapping](#api-mapping)
- [Migrating incrementally](#migrating-incrementally)
- [Checklist](#checklist)

---

## Why migrate

| Problem in a large GetX app | What rxget does about it |
| --------------------------- | ------------------------ |
| Reactive variables are declared anywhere and nobody owns closing them | Every `Rx` lives in a private `GetxState` whose `onClose()` is abstract and called by the controller |
| Any widget can write any controller's `Rx` | State and its `Rx` fields are private; the controller is the only writer |
| Controllers outlive their screens, or get deleted under a screen that still uses them | `GetInWidget` ties lifetime to the subtree; scopes share an instance and it is deleted only when the last one unmounts |
| Route-bound lifetimes (`Bindings`, `SmartManagement`) break with other routers | Lifetimes follow the widget tree — works with `go_router`, `Navigator`, tabs, dialogs |
| A framework-sized dependency: routing, HTTP, i18n, dialogs, utils | Only state + DI; depends on nothing but Flutter |
| "Used after dispose" errors that don't say which variable | Errors name where the value was declared and where it was closed |
| Conventions live in a wiki | An assertion, three lint rules and a code generator enforce them |
| `Obx` widgets keep subscriptions to values they no longer read | Dependencies are re-diffed every build and released |
| Hard to test: global `Get.to`, `Get.snackbar` from controllers | Controllers only change state; UI effects live in the tree (`Obl`) where widget tests see them |

You keep: the reactive syntax, `Obx`, `GetBuilder` + `update([ids])`, the
container API, workers and the controller lifecycle.

## What it costs

- **Ceremony.** A state class, private fields, getters and `onClose()` per
  controller. [`rxget_generator`](../../../rxget_generator/README.md) writes it
  for you from a schema class.
- **Routing, dialogs, HTTP and i18n need replacements.** This is usually the
  largest part of a migration, and it is really "stop using GetX as a
  framework", independent of rxget.
- **No coexistence in one file.** `get` and `rxget` both export `Get`, `Obx`,
  `GetxController`, so a file imports one or the other.

## Before you start: inventory

```bash
# Routing — must be replaced
grep -rnE "Get\.(to|off|offAll|back|toNamed|offNamed|arguments|parameters)|GetMaterialApp|GetCupertinoApp|GetPage|GetMiddleware" lib/
# Context-free UI — must be replaced
grep -rnE "Get\.(snackbar|dialog|bottomSheet|defaultDialog|rawSnackbar|showSnackbar|context|overlayContext)" lib/
# Other GetX framework features — must be replaced
grep -rnE "GetConnect|GetSocket|Translations|\.tr\b|\.trParams|Get\.(changeTheme|changeThemeMode|updateLocale|width|height|isDarkMode)|GetUtils|GetStorage|GetPlatform|context\.(width|height|isDarkMode)" lib/
# Removed widgets / APIs — have direct replacements
grep -rnE "GetView|GetWidget|GetX<|ObxValue|Observer\(|ValueBuilder|MixinBuilder|StateMixin|\.obx\(|GetStatus|SuperController|FullLifeCycle|Get\.putAsync|Get\.create|Bindings|BindingsBuilder|GetResponsive|GetSingleTickerProviderStateMixin|GetTickerProviderStateMixin" lib/
# Ports directly
grep -rnE "\.obs\b|Obx\(|GetBuilder|Get\.(put|find|lazyPut|delete)|ever\(|once\(|everAll\(" lib/ | wc -l
# Removed workers — rebuild with ever + Timer
grep -rnE "debounce\(|interval\(|Debouncer" lib/
```

## Step 1 — replace routing

Do this **while still on GetX**.

```dart
// Before
GetMaterialApp(
  getPages: [
    GetPage(name: '/profile', page: () => const ProfileView(), binding: ProfileBinding()),
  ],
);
Get.toNamed('/profile', arguments: userId);
Get.back();

// After (go_router; plain Navigator works too)
MaterialApp.router(routerConfig: router);
context.push('/profile/$userId');
context.pop();
```

`Get.arguments` becomes constructor parameters or route parameters.
Navigation triggered by a controller becomes state plus an `Obl` (step 3).

## Step 2 — replace Bindings

```dart
// Before
class ProfileBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => ProfileRepository());
    Get.lazyPut(() => ProfileController(Get.find()));
  }
}

// After — the page owns its dependencies
GoRoute(
  path: '/profile/:id',
  builder: (_, s) => GetInWidget(
    dependencies: [
      GetIn<ProfileRepository>(() => ProfileRepository()),
      GetIn<ProfileController>(
        () => ProfileController(Get.find(), userId: s.pathParameters['id']!),
      ),
    ],
    child: const ProfileView(),
  ),
);
```

App-wide bindings (`initialBinding`) become `Get.put(..., permanent: true)` in
`main()`.

## Step 3 — replace context-free UI

Controllers stop showing UI. They set state; the tree reacts with `Obl`.

```dart
// Before — inside a controller
Get.snackbar('Error', message);
Get.toNamed('/done');

// After — state
class _CheckoutState extends GetxState {
  final _error = Rxn<String>();
  final _completed = false.obs;
  String? get error => _error.value;
  bool get completed => _completed.value;

  @override
  void onClose() {
    _error.close();
    _completed.close();
  }
}

// After — view
Obl(
  () {
    final s = controller.state;
    if (s.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.error!)));
      controller.clearError();
    }
    if (s.completed) context.go('/done');
  },
  child: const CheckoutForm(),
)
```

## Step 4 — replace GetConnect, translations, themes and utils

| GetX                                   | Replace with |
| -------------------------------------- | ------------ |
| `GetConnect`, `GetSocket`              | `dio`, `http`, `web_socket_channel` |
| `Translations`, `.tr`, `Get.updateLocale` | `flutter_localizations` + `intl`, or `slang` |
| `Get.changeTheme`, `Get.isDarkMode`    | a `ThemeController` with an `Rx<ThemeMode>` + `Obx` around `MaterialApp` |
| `Get.width`, `context.width`           | `MediaQuery.sizeOf(context)` |
| `GetUtils`, `GetPlatform`              | your own helpers, `dart:io`/`kIsWeb` |
| `GetStorage`                           | `shared_preferences`, `hive`, … |

## Step 5 — switch the dependency

```yaml
dependencies:
-  get: ^4.6.6
+  rxget: ^2.0.0
```

```bash
# macOS sed; on Linux drop the '' after -i
grep -rl "package:get/get.dart" lib/ test/ \
  | xargs sed -i '' "s|package:get/get.dart|package:rxget/rxget.dart|g"
```

rxget requires Dart ≥ 3.9 and Flutter ≥ 3.22.

## Step 6 — port the controllers

This is the only non-mechanical part. `GetxController` is now generic over a
private `GetxState`, and `GetxController` without a type argument asserts in
debug.

```dart
// Before
class CounterController extends GetxController {
  var count = 0.obs;
  var name = ''.obs;
  bool isLoading = false;

  void increment() => count++;
  void setName(String v) => name.value = v;
}
```

```dart
// After
class _CounterState extends GetxState {
  final _count = 0.obs;
  final _name = ''.obs;
  bool isLoading = false;          // plain field: shown via GetBuilder + update()

  int get count => _count.value;
  String get name => _name.value;

  @override
  void onClose() {
    _count.close();
    _name.close();
  }
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++;
  void setName(String v) => state._name.value = v;
}
```

Per controller:

1. Create `class _XState extends GetxState` **in the same library** as the
   controller (same file, or a `part`).
2. Move every field into it. Make each `Rx` `final` and private (`_name`), and
   add a public getter returning `.value` (or the collection).
3. Implement `onClose()` closing every `Rx` — or use the generator.
4. Change the controller to `extends GetxController<_XState>` with
   `@override final state = _XState();` (never a getter that builds a new one).
5. Rewrite writes as `state._x.value = …`; `count++` on an `Rx` becomes
   `state._count.value++`.
6. Keep `onInit`/`onReady`/`onClose`. If you override `onClose`, call
   `super.onClose()` — it closes the state.

With the generator, step 1–3 become a schema:

```dart
part 'counter_controller.g.dart';

@getxState
class CounterState {
  CounterState({this.count = 0, this.name = '', this.isLoading = false});
  int count;
  String name;
  @update
  bool isLoading;
}
```

### Controllers with no UI state

`GetxController<_State>` is the only controller base class (GetX's
`RxController` is not available). A service or coordinator that needs
`onInit`/`onClose` becomes `GetxController<_ServiceState>`, with its state
holding whatever status it exposes. One with no lifecycle becomes a plain
class.

### StateMixin

```dart
// Before
class UserController extends GetxController with StateMixin<User> {
  void load() async {
    change(null, status: RxStatus.loading());
    try {
      change(await repo.fetch(), status: RxStatus.success());
    } catch (e) {
      change(null, status: RxStatus.error('$e'));
    }
  }
}
// view: controller.obx((user) => Text(user!.name), onLoading: ..., onError: ...)

// After
class _UserState extends GetxState {
  final _user = Rxn<User>();
  final _loading = false.obs;
  final _error = Rxn<String>();
  User? get user => _user.value;
  bool get loading => _loading.value;
  String? get error => _error.value;
  @override
  void onClose() { _user.close(); _loading.close(); _error.close(); }
}
// view:
Obx(() {
  final s = controller.state;
  if (s.loading) return const CircularProgressIndicator();
  if (s.error != null) return Text(s.error!);
  return Text(s.user?.name ?? '');
});
```

### SuperController / FullLifeCycleController

Mix in Flutter's `WidgetsBindingObserver` and register it in `onInit` /
remove it in `onClose` (see [lifecycle.md](lifecycle.md#controllers-as-flutter-observers)).

## Step 7 — fix the views

```dart
// Before
class ProfileView extends GetView<ProfileController> {
  @override
  Widget build(BuildContext context) =>
      Obx(() => Text(controller.name.value));
}

// After
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});
  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ProfileController>();
    return Obx(() => Text(controller.state.name));
  }
}
```

- `controller.x.value` → `controller.state.x`.
- `controller.x(newValue)` / `controller.x.value = …` from a widget → a
  controller method.
- `GetX<T>(init: ..., builder: ...)` → `GetInWidget` + `Obx`.
- `ObxValue((v) => ..., false.obs)` → a `StatefulWidget`, or an `Obx` reading a
  controller value.
- `MixinBuilder` → `GetBuilder` whose builder contains an `Obx`.

## Step 8 — scope the dependencies

```dart
// Before — registered somewhere, deleted (hopefully) somewhere else
Get.put(ProfileController());

// After — lifetime is the subtree
GetInWidget(
  dependencies: [GetIn<ProfileController>(() => ProfileController())],
  child: const ProfileView(),
)
```

Keep `Get.put(..., permanent: true)` for true app-wide services.

## Step 9 — port the tests

- Tests can read `controller.state.x` but cannot write `state._x` — drive state
  through controller methods, constructor parameters or fakes.
- Drop `Get.testMode = true` (not present). Tear down with:
  ```dart
  tearDown(Get.reset); // closes every created controller, then clears
  ```
- Tests that asserted on `Get.snackbar` / navigation now assert on state (unit)
  or on `find.byType(SnackBar)` (widget).

See [testing.md](testing.md).

## Step 10 — turn on the lints

`rxget_lint` flags public state classes, public `Rx` fields and `Rx` fields
outside a `GetxState`. It is not on pub.dev yet; point the analyzer at a local
checkout (Dart ≥ 3.10):

```yaml
# analysis_options.yaml
plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint
    diagnostics:
      avoid_rx_outside_getx_state: false   # re-enable once services are ported
```

See the [rxget_lint README](../../../rxget_lint/README.md).

## API mapping

### Kept (same or nearly the same)

| GetX | rxget |
| ---- | ----- |
| `.obs`, `Rx<T>`, `RxInt`, `RxList`, `RxMap`, `RxSet`, `Rxn<T>` … | same |
| `Obx` | same |
| `GetBuilder<T>`, `update([ids])`, `id`, `tag`, `init`, `filter`, `autoRemove`, `assignId`, `global` | same |
| `Get.put`, `Get.lazyPut`, `Get.putOrFind`, `Get.find`, `Get.delete`, `Get.deleteAll`, `Get.replace`, `Get.lazyReplace`, `Get.reload`, `Get.reloadAll`, `Get.isRegistered`, `Get.isPrepared`, `tag`, `permanent`, `fenix` | same |
| `ever`, `once`, `everAll`, `Worker`, `Workers` | same; callbacks run in a microtask after the write |
| `onInit`, `onReady`, `onClose`, `initialized`, `isClosed` | same |
| `GetxController` | now `GetxController<_PrivateState>` |
| `Get.reset()` | exists — calls `onClose()` on every created instance (permanent included), then clears the registry; `clearRouteBindings` is deprecated |

### Changed or replaced

| GetX | rxget |
| ---- | ----- |
| `Bindings`, `BindingsBuilder`, `GetPage.binding`, `initialBinding` | `GetInWidget` / `Get.put` in `main()` |
| `Get.putAsync` | `await` then `Get.put` |
| `Get.create` | `Get.spawn` |
| `RxController` | `GetxController<_State>` (services included) |
| `GetView<T>`, `GetWidget<T>` | `StatelessWidget` + `Get.find<T>()` in `build` |
| `GetX<T>` widget | `GetInWidget` + `Obx` |
| `ObxValue`, `Observer` | `Obx` (or `StatefulWidget` for local UI state) |
| `ValueBuilder` | `StatefulWidget` + `setState` |
| `MixinBuilder` | `GetBuilder` containing an `Obx` |
| `StateMixin`, `RxStatus`/`GetStatus`, `.obx()` | `loading`/`error` reactive fields + `Obx` |
| `SuperController`, `FullLifeCycleController` | `GetxController<_S> with WidgetsBindingObserver` |
| `GetSingleTickerProviderStateMixin`, `GetTickerProviderStateMixin` | Flutter's ticker mixins on a `State` |
| `debounce`, `interval` workers | `ever` + a `Timer` cancelled in `onClose()` (see [workers.md](workers.md#debounce-and-throttle)) |
| `SmartManagement` route-based disposal | `GetInWidget` scoping (`keepFactory` only sets the `lazyPut` `fenix` default) |

### Removed (use another package)

| GetX | Replace with |
| ---- | ------------ |
| `GetMaterialApp`, `Get.to/off/back`, `GetPage`, `GetMiddleware` | `go_router` or `Navigator` |
| `Get.snackbar`, `Get.dialog`, `Get.bottomSheet` | `ScaffoldMessenger`, `showDialog`, `showModalBottomSheet` via `Obl` |
| `GetConnect`, `GetSocket` | `dio`, `http` |
| `Translations`, `.tr` | `intl`, `slang` |
| `Get.changeTheme` | a theme controller + `Obx` |
| `GetUtils`, `GetPlatform`, `context.width` | your own helpers, `MediaQuery` |
| `GetStorage` | `shared_preferences`, `hive` |

## Migrating incrementally

Because the packages collide on names, migrate feature by feature with a hard
boundary, not file by file:

1. Remove GetX routing across the app (still on GetX).
2. Remove context-free UI, `GetConnect`, translations (still on GetX).
3. Switch the dependency and imports in one change.
4. Port controllers one feature at a time; run that feature's tests each time.
5. Enable the lints; re-enable `avoid_rx_outside_getx_state` last.

Steps 1–2 are the expensive ones. Budget them honestly before you start.

## Checklist

- [ ] No `GetMaterialApp`, `Get.to*`, `Get.back`, `GetPage`.
- [ ] No `Get.snackbar`/`dialog`/`bottomSheet`; UI effects via `Obl`.
- [ ] No `GetConnect`, `.tr`, `Get.changeTheme`, `GetUtils`.
- [ ] `pubspec.yaml` depends on `rxget`, not `get`; imports updated.
- [ ] Every controller is `GetxController<_PrivateState>` with `final state = …`.
- [ ] Every `Rx` is private, inside a `GetxState`, and closed in its `onClose()`.
- [ ] Views read `controller.state.x` (no `.value`, no writes).
- [ ] Screen controllers are provided by `GetInWidget`; app services are `permanent`.
- [ ] No `GetView`, `GetX<T>`, `ObxValue`, `StateMixin`, `Bindings`, `putAsync`, `Get.create`.
- [ ] Tests tear down with `tearDown(Get.reset)`.
- [ ] `rxget_lint` enabled; no warnings.
