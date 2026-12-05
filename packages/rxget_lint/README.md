# rxget_lint

An analyzer plugin that enforces [rxget](https://pub.dev/packages/rxget)'s
state-ownership rules in your editor and in `dart analyze` / `flutter analyze`.

| Rule | Flags | Quick fix |
| ---- | ----- | --------- |
| [`getx_state_must_be_private`](#getx_state_must_be_private) | a class extending `GetxState` whose name is public | add `_` prefix |
| [`avoid_public_rx_declaration`](#avoid_public_rx_declaration) | a public `Rx` field inside a `GetxState` subclass | add `_` prefix |
| [`avoid_rx_outside_getx_state`](#avoid_rx_outside_getx_state) | an `Rx` field in any class that is not a `GetxState` subclass | — |

All three are **warnings** and are **enabled by default** once the plugin is on.

## Requirements

- Dart SDK **3.10** or newer (analyzer plugin support was added in 3.10).
- `rxget_lint` is **not published on pub.dev yet**. Use it from a local checkout
  of the [rxget repository](https://github.com/sugithGit/rxget).

## Setup

Analyzer plugins are configured in `analysis_options.yaml` — do **not** add
`rxget_lint` to `pubspec.yaml`.

```yaml
# analysis_options.yaml
plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint
```

Then restart the Dart analysis server (VS Code: *Dart: Restart Analysis
Server*; IntelliJ/Android Studio: *Restart Dart Analysis Server*). Restart it
again after any change to the `plugins:` section. The rules also run in
`dart analyze` and `flutter analyze`, so they work in CI.

## Rules

### getx_state_must_be_private

> Classes extending GetxState must be private (prefixed with "_"). State classes
> should only be accessible within the controller file.

Checks every class whose superclass chain includes rxget's `GetxState`.

```dart
// BAD
class CounterState extends GetxState {
  final _count = 0.obs;
  @override
  void onClose() => _count.close();
}

// GOOD
class _CounterState extends GetxState {
  final _count = 0.obs;
  @override
  void onClose() => _count.close();
}
```

**Why:** a public state class can be imported and constructed by a view, which
bypasses the controller. `GetxController` also asserts this at runtime; the lint
catches it before you run.

**Quick fix:** *Make GetxState class private by adding "_" prefix* — renames
the declaration. Update references in the same library (the controller's type
argument) if your IDE does not.

### avoid_public_rx_declaration

> Rx variables must be declared as private (prefixed with "_") inside GetxState.
> Exposing Rx fields publicly breaks reactive state encapsulation.

Checks non-static fields of `GetxState` subclasses whose type (declared or
inferred) is an rxget reactive type — `Rx`, `Rxn`, `RxInt`, `RxnInt`,
`RxDouble`, `RxnDouble`, `RxNum`, `RxnNum`, `RxString`, `RxnString`, `RxBool`,
`RxnBool`, `RxList`, `RxMap`, `RxSet`, `GetListenable` or a subclass — or whose
initializer is `.obs` / `.obs<T>()` / an Rx constructor.

```dart
// BAD
class _CounterState extends GetxState {
  final count = 0.obs;
  final name = Rx<String>('');
  ...
}

// GOOD
class _CounterState extends GetxState {
  final _count = 0.obs;
  final _name = Rx<String>('');

  int get count => _count.value;
  String get name => _name.value;
  ...
}
```

**Why:** a public `Rx` lets any widget write state directly, so the controller
is no longer the single writer.

**Quick fix:** *Make Rx variable private by adding "_" prefix* — renames the
field declaration. Then update usages and add a public getter.

### avoid_rx_outside_getx_state

> Rx variables should only be declared inside a GetxState subclass. Creating
> .obs or Rx variables without GetxState and its disposal system can lead to
> memory leaks and maintainability issues.

Checks non-static fields of every class that is **not** a `GetxState` subclass
— controllers, `RxController`s, services, widgets' `State`s — using the same
reactive-type detection as above. Top-level and local variables are not checked.

```dart
// BAD
class CartController extends GetxController<_CartState> {
  final total = 0.0.obs;          // owned by nobody
  @override
  final state = _CartState();
}

// GOOD
class _CartState extends GetxState {
  final _total = 0.0.obs;
  double get total => _total.value;
  @override
  void onClose() => _total.close();
}
```

**Why:** reactive values outside a `GetxState` are not closed by the
controller's `onClose()`.

No quick fix — move the field into the state class.

## Disabling a rule

Warnings are on by default; turn one off under `diagnostics:`:

```yaml
plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint
    diagnostics:
      avoid_rx_outside_getx_state: false
```

Useful while migrating a GetX codebase: port controllers to the typed-state
shape first, then turn the rule back on.

## Suppressing a single report

```dart
// ignore: rxget_lint/avoid_rx_outside_getx_state
final legacy = 0.obs;
```

```dart
// ignore_for_file: rxget_lint/avoid_rx_outside_getx_state
```

## Development

```bash
cd packages/rxget_lint
dart pub get
dart analyze
```

Rules live in `lib/src/lints/`, and are registered in `lib/main.dart`.
