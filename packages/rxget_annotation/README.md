# rxget_annotation

Annotations for [rxget](https://pub.dev/packages/rxget) code generation. Use
with [`rxget_generator`](https://pub.dev/packages/rxget_generator) to generate
`GetxState` classes instead of writing them by hand.

```yaml
dependencies:
  rxget: ^2.0.0
  rxget_annotation: ^0.0.2

dev_dependencies:
  build_runner: ^2.17.1
  rxget_generator: ^1.0.3
```

## `@getxState`

Marks a class as a **state schema**. Its fields describe the state; the
generator produces a private `_ClassName extends GetxState` with private `Rx`
fields, public getters/setters and an `onClose()` that closes them.

```dart
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'counter_controller.g.dart';

@getxState
class CounterState {
  CounterState({this.count = 0, this.isEditing = false});

  int count;          // reactive → Rx<int>

  @update
  bool isEditing;     // plain field → use controller.update()
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++;
}
```

## `@update`

Marks a field (or its constructor parameter) as **non-reactive**. It becomes a
plain field with a getter and setter, is not closed in `onClose()`, and changes
to it are shown with `GetBuilder` after the controller calls `update()`.

Use it for values that change together and are displayed together (form
flags), or that never need to rebuild anything on their own.

See the [generator README](https://pub.dev/packages/rxget_generator) for the
full type mapping and rules.
