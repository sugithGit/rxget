# rxget for AI Coding Agents

This page is written for AI coding agents (Claude Code, Cursor, Copilot,
Codex, …) generating or editing Flutter code that uses **rxget**. It is
deliberately prescriptive: follow the templates and rules exactly and the code
will compile, pass the lints, dispose correctly and be testable.

Humans: this is also the shortest complete summary of the rules.

- [Identify the library first](#identify-the-library-first)
- [Hard rules](#hard-rules)
- [Canonical file layout](#canonical-file-layout)
- [Templates](#templates)
  - [State + controller (generated — the default)](#state--controller-generated--the-default)
  - [State + controller (hand-written — exceptions only)](#state--controller-hand-written--exceptions-only)
  - [Screen with scoped controller](#screen-with-scoped-controller)
  - [View](#view)
  - [Side effects](#side-effects)
  - [App-wide service](#app-wide-service)
  - [Test](#test)
- [Decision tables](#decision-tables)
- [APIs that do not exist in rxget](#apis-that-do-not-exist-in-rxget)
- [Common mistakes and their fixes](#common-mistakes-and-their-fixes)
- [Verification loop](#verification-loop)
- [Checklist before you finish](#checklist-before-you-finish)

---

## Identify the library first

- `import 'package:rxget/rxget.dart';` → rxget. Use this guide.
- `import 'package:get/get.dart';` → GetX. **Do not** apply GetX knowledge to
  rxget code, and do not mix the two imports in one file.
- rxget looks like GetX but **removes** routing, dialogs, `GetView`, `GetX<T>`,
  `ObxValue`, `StateMixin`, `Bindings`, `Get.putAsync`, `Get.create`, and
  **requires** a private typed state on every `GetxController`.

## Hard rules

0. **Generate state; never write it by hand.** Describe each state as a
   `@getxState` schema class and run `dart run build_runner build -d`. Do not
   hand-write a `GetxState`, its getters, setters or `onClose()`, and never
   edit `*.g.dart`. If the project lacks `rxget_annotation`/`rxget_generator`,
   add them instead of writing boilerplate. Hand-write only what the generator
   cannot produce (a custom `Rx` subtype, a `debugLabel`), with a comment
   saying why. Rules 1–6 describe what the generator guarantees and still
   apply to any hand-written exception.

   **Why this is rule 0:** rxget prevents GetX's memory leaks only if every
   `Rx` is closed. `GetxState.onClose()` is abstract, so the compiler checks
   that it *exists* — not that it closes every field — and no lint rule checks
   that either. A hand-written state that misses one `Rx` leaks it exactly like
   a GetX controller. A generated `onClose()` is built from the field list and
   cannot miss one.

   **Make sure the tooling is on.** If `pubspec.yaml` lacks
   `rxget_annotation` (dependency) or `rxget_generator` + `build_runner`
   (dev dependencies), add them:

   ```yaml
   dependencies:
     rxget_annotation: ^0.0.2
   dev_dependencies:
     build_runner: ^2.17.1
     rxget_generator: ^1.0.3
   ```

   If `analysis_options.yaml` has no `plugins: rxget_lint:` entry, tell the
   user to add it (it needs a path to their rxget checkout; it is not on
   pub.dev yet). Without it, `Rx` fields outside a `GetxState` — the other
   way to leak — are not reported.

1. **Every reactive value (`.obs`, `Rx…`) is a private, `final` field of a
   private class that `extends GetxState`.** Never in a controller, widget,
   service, or at top level.
2. **The state class is private** (`_FooState`) and lives in the **same
   library** as its controller (same file, or a `part` of it). `GetxController`
   asserts the `_` prefix in debug builds.
3. **`GetxState.onClose()` closes every `Rx` the state declares**, exactly once.
4. **The controller is `GetxController<_FooState>` and declares
   `@override final state = _FooState();`** — a field, never a getter that
   constructs a new instance.
5. **Only the controller writes state** — through the generated setter
   (`state.count++`) or the private field (`state._count.value++`). Generated
   setters are public, so this is on you: views never assign. Views and other
   classes read public getters and call controller methods.
6. **State exposes plain getters** (`int get count => _count.value;`). Views
   never see `.value` or an `Rx` type.
7. **Screen controllers are provided by `GetInWidget`** with
   `GetIn<T>(() => T(...))`. App-wide services use
   `Get.put(..., permanent: true)` in `main()`.
8. **Resolve controllers with `Get.find<T>()` inside `build`** (or in the
   factory of another `GetIn`), never in a field initializer.
9. **Every `Obx`/`Obl` callback reads at least one reactive value
   synchronously.** Otherwise `ObxError` is thrown.
10. **Controllers never show UI or navigate.** They set state; an `Obl` in the
    tree reacts.
11. **Override `onInit`/`onClose` with `super` calls** (`super.onInit()` first,
    `super.onClose()` last). Dispose workers, timers, `TextEditingController`s
    in `onClose()` before `super.onClose()`.
12. **Async methods return `Future`** so tests can await them, and check
    `isClosed` after `await` before side effects.

## Canonical file layout

```
lib/
  features/
    profile/
      profile_controller.dart      # _ProfileState (or `part`) + ProfileController
      profile_state.dart           # optional: `part of 'profile_controller.dart'`
      profile_page.dart            # GetInWidget providing ProfileController
      profile_view.dart            # widgets: Get.find + Obx/GetBuilder/Obl
      profile_repository.dart      # abstract class + implementation
test/
  features/
    profile/
      profile_controller_test.dart # unit tests
      profile_view_test.dart       # widget tests
```

## Templates

### State + controller (generated — the default)

Always start here. Add `rxget_annotation` (dependency) and `rxget_generator` +
`build_runner` (dev dependencies) if the project lacks them.

```dart
// lib/features/counter/counter_controller.dart
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'counter_controller.g.dart';

@getxState
class CounterState {               // public schema; the generator emits _CounterState
  CounterState({this.count = 0, this.title = 'Counter', this.isEditing = false});
  int count;                       // → final Rx<int> _count + get/set count
  String title;                    // → final Rx<String> _title + get/set title
  @update
  bool isEditing;                  // → plain bool (use update())
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state.count++;   // generated setter, used only in the controller
  void toggleEditing() {
    state.isEditing = !state.isEditing;
    update();
  }
}
```

Then run `dart run build_runner build --delete-conflicting-outputs`. Never edit
`*.g.dart` by hand. Nullable fields become `Rxn<T>`; `List`/`Map`/`Set` become
`RxList`/`RxMap`/`RxSet`. A `const []` default produces an unmodifiable list —
replace the value (`state.items = [...state.items, x]`) instead of
calling `add`. Getters written in the schema are ignored; put derived values in
an extension on the generated class in the same library:

```dart
extension CounterDerived on _CounterState {
  bool get isZero => count == 0;
}
```

### State + controller (hand-written — exceptions only)

This is what the generator produces. Write it by hand only for the exceptions
in rule 0, and say why in a comment.

```dart
// lib/features/profile/profile_controller.dart
import 'package:flutter/foundation.dart';
import 'package:rxget/rxget.dart';

import 'profile_repository.dart';

class _ProfileState extends GetxState {
  final _name = ''.obs;
  final _tags = <String>[].obs;
  final _avatar = Rxn<String>();
  final _loading = false.obs;
  final _error = Rxn<String>();
  bool isEditing = false; // plain: GetBuilder + update()

  String get name => _name.value;
  List<String> get tags => _tags;
  String? get avatar => _avatar.value;
  bool get loading => _loading.value;
  String? get error => _error.value;

  @override
  void onClose() {
    _name.close();
    _tags.close();
    _avatar.close();
    _loading.close();
    _error.close();
  }
}

class ProfileController extends GetxController<_ProfileState> {
  ProfileController(this._repo);
  final ProfileRepository _repo;

  @override
  final state = _ProfileState();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    state._loading.value = true;
    state._error.value = null;
    try {
      final p = await _repo.fetch();
      if (isClosed) return;
      state._name.value = p.name;
      state._tags.assignAll(p.tags);
      state._avatar.value = p.avatarUrl;
    } catch (e) {
      state._error.value = '$e';
    } finally {
      state._loading.value = false;
    }
  }

  void rename(String v) => state._name.value = v;
  void addTag(String t) => state._tags.add(t);
  void clearError() => state._error.value = null;

  void toggleEditing() {
    state.isEditing = !state.isEditing;
    update();
  }
}
```

### Screen with scoped controller

```dart
// lib/features/profile/profile_page.dart
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetInWidget(
      dependencies: [
        GetIn<ProfileRepository>(() => HttpProfileRepository(Get.find())),
        GetIn<ProfileController>(() => ProfileController(Get.find())),
      ],
      child: const ProfileView(),
    );
  }
}
```

`GetInWidget` registers its dependencies once, at mount, and disposes exactly
those (in reverse order) at unmount, so parent rebuilds are harmless. Do not
change the dependency list of a mounted `GetInWidget` (debug builds assert);
to swap it — e.g. a different user id — give the `GetInWidget` a new `Key`:
`GetInWidget(key: ValueKey(userId), dependencies: [...], child: ...)`.

### View

```dart
// lib/features/profile/profile_view.dart
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<ProfileController>();
    return Scaffold(
      appBar: AppBar(title: Obx(() => Text(c.state.name))),
      body: Obx(() {
        final s = c.state;
        if (s.loading) return const Center(child: CircularProgressIndicator());
        if (s.error != null) return Center(child: Text(s.error!));
        return ListView(children: [for (final t in s.tags) Text(t)]);
      }),
      floatingActionButton: GetBuilder<ProfileController>(
        autoRemove: false, // lifetime is owned by GetInWidget
        builder: (c) => FloatingActionButton(
          onPressed: c.toggleEditing,
          child: Icon(c.state.isEditing ? Icons.check : Icons.edit),
        ),
      ),
    );
  }
}
```

### Side effects

```dart
Obl(
  () {
    final error = c.state.error;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      c.clearError();
    }
  },
  child: const ProfileForm(),
)
```

Reactions that do not need the tree (persist, refetch) are
[workers](workers.md) (`ever`, `once`, `everAll`) created in `onInit` and
disposed in `onClose`. For debounce/throttle, pair `ever` with a `Timer` and
cancel it in `onClose`.

### App-wide service

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance(); // no Get.putAsync
  Get.put<SharedPreferences>(prefs, permanent: true);
  Get.put<HttpClient>(HttpClient(), permanent: true);
  runApp(const App());
}
```

### Test

```dart
// test/features/profile/profile_controller_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';
import 'package:my_app/features/profile/profile_controller.dart';
import 'package:my_app/features/profile/profile_repository.dart';

class FakeProfileRepository implements ProfileRepository {
  Profile result = const Profile(name: 'Ann', tags: ['a'], avatarUrl: null);
  Object? error;

  @override
  Future<Profile> fetch() async {
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(Get.reset); // closes every controller, then clears the registry

  test('load fills state', () async {
    final c = Get.put(ProfileController(FakeProfileRepository()));
    await c.load();
    expect(c.state.name, 'Ann');
    expect(c.state.loading, isFalse);
  });

  test('load records error', () async {
    final repo = FakeProfileRepository()..error = Exception('x');
    final c = Get.put(ProfileController(repo));
    await c.load();
    expect(c.state.error, contains('x'));
  });

  testWidgets('screen shows name and disposes on exit', (tester) async {
    Get.put<ProfileRepository>(FakeProfileRepository());
    await tester.pumpWidget(MaterialApp(
      home: GetInWidget(
        dependencies: [GetIn<ProfileController>(() => ProfileController(Get.find()))],
        child: const ProfileView(),
      ),
    ));
    await tester.pump();
    expect(find.text('Ann'), findsWidgets);

    final c = Get.find<ProfileController>();
    await tester.pumpWidget(const SizedBox());
    expect(c.isClosed, isTrue);
  });
}
```

Testing facts agents get wrong:

- Tests **cannot** write `state._x` (private to another library). Drive state
  through controller methods, constructor parameters and fakes.
- `tearDown(Get.reset)` is the whole teardown: it calls `onClose()` on every
  created instance (permanent included) and empties the container.
- `Get.put` does not overwrite (it keeps the old instance); register fakes **before** the code under test
  registers the real thing, or use `Get.replace`.
- `onReady()` never runs in plain `test()`; it needs a frame (`testWidgets`).
- `ever`/`once`/`everAll` callbacks (and `rx.listen`/`rx.stream`) run in a
  microtask after the write. Yield before asserting:
  `await Future<void>.delayed(Duration.zero);`.
- `Obx`/`GetBuilder` changes need exactly one `await tester.pump()`. An `Obl`
  effect runs by the next `pump()`, not synchronously on the write.
- A `Timer` your controller started (debounce/throttle) must be cancelled or
  elapsed **inside** the `testWidgets` body — `Get.delete` the controller (its
  `onClose()` cancels it) or `pump` past the delay; `tearDown` is too late for
  Flutter's "A Timer is still pending" check.

Full guide: [testing.md](testing.md).

## Decision tables

**Which widget?**

| Need | Use |
| ---- | --- |
| Show reactive values | `Obx(() => …)` around the smallest widget |
| Show plain fields updated with `update()` | `GetBuilder<T>(builder: (c) => …)` |
| Rebuild only one section on `update()` | `GetBuilder<T>(id: 'x', …)` + `update(['x'])` |
| Snackbar / dialog / navigation on state change | `Obl(() { … }, child: …)` |
| Provide a controller to a screen | `GetInWidget(dependencies: [GetIn<T>(() => T())], child: …)` |
| Widget-local UI state (hover, animation) | `StatefulWidget` |

**Which registration?**

| Need | Use |
| ---- | --- |
| Screen/subtree controller | `GetIn<T>(() => T())` in `GetInWidget` |
| Must start immediately (timer, fetch before any `find`) | `GetIn<T>(…, lazy: false)` |
| App-lifetime service | `Get.put<T>(…, permanent: true)` in `main()` |
| Created on first use, app-wide | `Get.lazyPut<T>(() => …)` |
| Re-creatable after delete | `Get.lazyPut(…, fenix: true)` |
| New instance per lookup | `Get.spawn<T>(() => …)` |
| Several instances of one type | `tag:` on `GetIn`/`put`/`find`/`GetBuilder` |
| Async construction | `await` it, then `Get.put` |

**Which base class?**

| Needs | Use |
| ----- | --- |
| UI state (any `Rx` or `update()` fields) | `GetxController<_State>` |
| Lifecycle only (a service) | `GetxController<_State>`; its state holds the status it exposes |
| No lifecycle | a plain class |

`GetxController<_State>` is the only controller base class; `RxController`
does not exist.

## APIs that do not exist in rxget

Do not generate any of these:

`GetMaterialApp`, `GetCupertinoApp`, `Get.to`, `Get.toNamed`, `Get.off*`,
`Get.back`, `Get.arguments`, `GetPage`, `GetMiddleware`, `Get.snackbar`,
`Get.dialog`, `Get.bottomSheet`, `Get.defaultDialog`, `Get.context`,
`GetConnect`, `GetSocket`, `Translations`, `.tr`, `Get.updateLocale`,
`Get.changeTheme`, `Get.isDarkMode`, `Get.width`, `context.width`, `GetUtils`,
`GetPlatform`, `GetStorage`, `Bindings`, `BindingsBuilder`, `Get.putAsync`,
`Get.create`, `Get.testMode`, `GetView`, `GetWidget`, `GetX<T>` (the widget),
`ObxValue`, `Observer`, `ValueBuilder`, `MixinBuilder`, `GetResponsiveView`,
`StateMixin`, `RxStatus`, `GetStatus`, `.obx(…)`, `change(…)`,
`RxController`, `SuperController`, `FullLifeCycleController`, `FullLifeCycleMixin`,
`GetSingleTickerProviderStateMixin`, `GetTickerProviderStateMixin`,
`debounce`, `interval`, `Debouncer`, an un-parameterised `GetxController`.

## Common mistakes and their fixes

| Mistake | Why it breaks | Fix |
| ------- | ------------- | --- |
| `class CounterController extends GetxController { final count = 0.obs; }` | No type argument → assertion; `Rx` outside `GetxState` (lint) | Move fields into `_CounterState`; `GetxController<_CounterState>` |
| `class CounterState extends GetxState` (public) | Assertion + `getx_state_must_be_private` | Rename to `_CounterState` |
| `final count = 0.obs;` inside a state | `avoid_public_rx_declaration`; views can write it | `final _count = 0.obs; int get count => _count.value;` |
| `_CounterState get state => _CounterState();` | New state on every access: writes vanish, UI never updates, wrong object closed | `@override final state = _CounterState();` |
| Hand-writing a `GetxState` | Nothing checks that `onClose()` closes every `Rx`; the first missed field leaks, as in GetX | `@getxState` schema + `build_runner` |
| `onClose()` forgets a field | Leak; listeners never released | Generate the state (or, for an exception, close every `Rx`) |
| Overriding `onClose` without `super.onClose()` | State is never closed | Call `super.onClose()` last |
| `Obx(() => Text(c.state.isEditing.toString()))` where `isEditing` is plain | No reactive read → `ObxError` / never updates | Make it `Rx`, or use `GetBuilder` + `update()` |
| `final n = c.state.count; Obx(() => Text('$n'))` | Read outside the builder → `ObxError` | Read inside: `Obx(() => Text('${c.state.count}'))` |
| `Obx(() => ListView.builder(itemBuilder: (_, i) => Text(c.state.items[i])))` only | `itemBuilder` runs outside the `Obx` scope | Read `items.length` in the builder, or `Obx` per item |
| Mutating a model inside `Rx<User>` and assigning it back to `.value` | Same reference → `==` → no notification | `_user.update((u) => u!..name = x)` (always notifies), or assign a `copyWith` |
| `RxList<int>()` then `.add` | Default is a const unmodifiable list | `<int>[].obs` |
| Calling `Get.snackbar` / navigating in a controller | API removed | Set state; react with `Obl` |
| `Get.find` in a widget's field initializer | May run before `GetInWidget.initState` | `Get.find` inside `build` |
| `Get.put(controller)` in `build` | Second call is ignored; controller never deleted | `GetInWidget` |
| `GetBuilder` as first resolver of a lazy `GetIn` controller | Deletes it on unmount while the scope lives | `autoRemove: false`, or `lazy: false` |
| No teardown between tests | Registrations and controllers leak into the next test | `tearDown(Get.reset)` |
| Asserting a worker's effect right after the write | Workers run in a later microtask | `await Future<void>.delayed(Duration.zero)` (or `tester.pump()`) first |
| Using `debounce(...)`/`interval(...)`/`Debouncer` | Removed from rxget | `ever` + a `Timer` cancelled in `onClose()` (see workers.md) |
| Starting a `Timer` without cancelling it in `onClose()` | Fires after the controller is gone; fails widget tests | `_timer?.cancel()` in `onClose()` before `super.onClose()` |
| Changing `GetInWidget.dependencies` on rebuild | Registered once at mount; debug assert | New `Key` on the `GetInWidget` |
| Writing `c.state._x.value = …` in a test | Private to another library — does not compile | Use controller methods / fakes |
| `import 'package:get/get.dart'` next to rxget | Name collisions | Use only `package:rxget/rxget.dart` |

## Verification loop

Run these after every change and fix everything they report:

```bash
dart run build_runner build --delete-conflicting-outputs   # regenerate every *.g.dart
dart format .
flutter analyze        # includes rxget_lint once the plugin is configured (rule 0)
flutter test
```

`rxget_lint` (configured via `plugins:` in `analysis_options.yaml`) reports:

- `getx_state_must_be_private` — quick fix: add `_` prefix (renames references
  in the same library too).
- `avoid_public_rx_declaration` — quick fix: add `_` prefix (renames references
  in the same library; add a public getter for readers in other libraries).
- `avoid_rx_outside_getx_state` — move the field into a `GetxState`.

Do not silence these with `// ignore:` unless the user asks.

## Checklist before you finish

- [ ] Only `package:rxget/rxget.dart` imported; no removed GetX APIs.
- [ ] Every state is generated from a `@getxState` schema; `*.g.dart` regenerated, not edited.
- [ ] Any hand-written state has a comment saying why, and closes every `Rx` it declares.
- [ ] Each controller: `GetxController<_XState>` + `@override final state = _XState();`.
- [ ] Each `Rx`: `final`, private, inside a private `GetxState`, closed in its `onClose()`.
- [ ] Views read getters only; all writes are controller methods.
- [ ] Screen controllers provided by `GetInWidget`; services `permanent` in `main()`.
- [ ] Every `Obx`/`Obl` reads a reactive value synchronously.
- [ ] `onInit`/`onClose` overrides call `super`; workers and controllers disposed.
- [ ] Generated files rebuilt; `flutter analyze` and `flutter test` pass.
- [ ] Tests added: controller unit tests, a widget test per screen, teardown
      with `tearDown(Get.reset)`.
