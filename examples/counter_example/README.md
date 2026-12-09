# counter_example

A Flutter counter app built with [rxget](../../packages/rxget) and
[rxget_generator](../../packages/rxget_generator). The state is a
`@getxState` schema; the generator writes the private `_CounterState`.

| File | What |
| ---- | ---- |
| `lib/counter_state.dart` | `@getxState` schema (`part of` the controller), with one `@update` field |
| `lib/counter_controller.dart` | `CounterController extends GetxController<_CounterState>` |
| `lib/counter_controller.g.dart` | Generated `_CounterState extends GetxState` — do not edit |
| `lib/main.dart` | `GetInWidget` scopes the controller; the view reads it with `Get.find` and `Obx` |

## Run

```bash
cd examples/counter_example
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerate *.g.dart
flutter run
```

The app depends on `rxget` and `rxget_generator` in this repository by path
(`rxget_annotation` comes from pub.dev), so changes to
`packages/rxget` or `packages/rxget_generator` are picked up after
regenerating.
