# rxget_generator

Code generator for [rxget](https://pub.dev/packages/rxget). Write a plain
schema class; get a private `GetxState` with private `Rx` fields, public
getters and setters, and an `onClose()` that closes every reactive field —
always in sync with the field list.

> **Generating state is the default in rxget projects.** Developers and AI
> agents should not hand-write `GetxState` classes. Write a schema and run the
> builder. Hand-write only what the generator cannot express (a custom `Rx`
> subtype, a `debugLabel`), with a comment saying why. Never edit `*.g.dart`.

## Setup

```yaml
dependencies:
  rxget: ^2.0.0
  rxget_annotation: ^0.0.2

dev_dependencies:
  build_runner: ^2.17.1
  rxget_generator: ^1.0.3
```

## Usage

Put the schema in the **same library** as the controller — either in the
controller file, or in a `part` of it — and declare the generated part:

```dart
// lib/counter/counter_controller.dart
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'counter_controller.g.dart';   // generated
part 'counter_state.dart';          // optional: schema in its own file

class CounterController extends GetxController<_CounterState> {
  CounterController({int initial = 0}) : state = _CounterState(count: initial);

  @override
  final _CounterState state;

  void increment() => state._count.value++;  // write through the private Rx
  void rename(String t) => state.title = t;  // or through the generated setter

  void toggleEditing() {
    state.isEditing = !state.isEditing;      // plain field…
    update();                                // …needs update()
  }
}
```

```dart
// lib/counter/counter_state.dart
part of 'counter_controller.dart';

@getxState
class CounterState {
  CounterState({
    this.count = 0,
    this.title = 'Counter',
    this.isEditing = false,
    this.note,
  });

  int count;
  String title;
  @update
  bool isEditing;
  String? note;
}
```

Run the builder:

```bash
dart run build_runner build --delete-conflicting-outputs   # once
dart run build_runner watch --delete-conflicting-outputs   # on every save
```

(`flutter pub run build_runner …` also works in Flutter projects.)

## Generated output

```dart
// counter_controller.g.dart — GENERATED CODE, DO NOT MODIFY BY HAND
part of 'counter_controller.dart';

class _CounterState extends GetxState {
  _CounterState({
    int count = 0,
    String title = 'Counter',
    bool isEditing = false,
    String? note,
  }) : _count = Rx<int>(count),
       _title = Rx<String>(title),
       _note = Rxn<String>(note),
       _isEditing = isEditing;

  // --- Reactive fields ---
  final Rx<int> _count;
  int get count => _count.value;
  set count(int value) => _count.value = value;

  final Rx<String> _title;
  String get title => _title.value;
  set title(String value) => _title.value = value;

  final Rxn<String> _note;
  String? get note => _note.value;
  set note(String? value) => _note.value = value;

  // --- Update fields (non-reactive) ---
  bool _isEditing;
  bool get isEditing => _isEditing;
  set isEditing(bool value) => _isEditing = value;

  // --- Lifecycle ---
  @override
  void onClose() {
    _count.close();
    _title.close();
    _note.close();
  }
}
```

## Schema rules

| Schema field | Generated |
| ------------ | --------- |
| `T name` | `final Rx<T> _name` + getter + setter, closed in `onClose()` |
| `T? name` | `final Rxn<T> _name` + getter + setter, closed |
| `List<E> name` | `final RxList<E> _name`, closed |
| `Map<K, V> name` | `final RxMap<K, V> _name`, closed |
| `Set<E> name` | `final RxSet<E> _name`, closed |
| `List<E>? name` (etc.) | `final Rxn<List<E>> _name`, closed |
| `@update T name` | plain `T _name` + getter + setter, **not** closed |

- The generated class is `_` + the schema class name and extends `GetxState`.
- Constructor parameters come from the schema's **unnamed constructor**: each
  field becomes a named parameter, keeping its default value and `required`.
  Give every non-nullable field a default or mark it `required`.
- `@update` may be placed on the field or on its constructor parameter.
- Static fields are ignored.
- Errors: `@getxState` on a non-class, or on a class with no instance fields.
- The schema class itself is never used at runtime; only `_CounterState` is.

## Notes

- **Collections with `const` defaults** (`this.items = const []`) are wrapped
  as-is, so the reactive list is unmodifiable. Replace the value rather than
  mutating it: `state._items.value = [...state.items, item];`, or give the
  field no default and pass a growable list from the controller.
- **Generated setters are public.** Any code holding the state can call
  `state.count = …`. Keep writes in the controller by convention — views should
  only call controller methods.
- Never edit `*.g.dart` by hand; commit them or regenerate in CI before
  `flutter analyze` / `flutter test`.

## See also

- [`rxget_annotation`](https://pub.dev/packages/rxget_annotation) — the annotations.
- [rxget state management guide](https://github.com/sugithGit/rxget/blob/master/packages/rxget/documentation/en_US/state_management.md).
