# hooks_rxget

[`flutter_hooks`](https://pub.dev/packages/flutter_hooks) integration for
[rxget](https://pub.dev/packages/rxget): scope a controller to a `HookWidget`
with one line.

```dart
final controller = useGetIn(GetIn<CounterController>(() => CounterController()));
```

## Install

```yaml
dependencies:
  rxget: ^1.0.0
  flutter_hooks: ^0.21.3+1
  hooks_rxget: ^0.0.2
```

## Usage

```dart
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_rxget/hooks_rxget.dart';
import 'package:rxget/rxget.dart';

// counter_controller.dart
class _CounterState extends GetxState {
  final _count = 0.obs;
  int get count => _count.value;

  @override
  void onClose() => _count.close();
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++;
}

// counter_page.dart
class CounterPage extends HookWidget {
  const CounterPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = useGetIn(
      GetIn<CounterController>(() => CounterController()),
    );

    return Scaffold(
      body: Center(child: Obx(() => Text('${controller.state.count}'))),
      floatingActionButton: FloatingActionButton(
        onPressed: controller.increment,
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

## `useGetIn<T>(GetIn<T> getIn) → T`

It does exactly what `GetInWidget` does for one dependency, tied to the hook's
lifetime:

| When | What happens |
| ---- | ------------ |
| First build (`initHook`) | `getIn.register()`: registers `T` (`Get.lazyPut` by default, `Get.put` with `lazy: false`), or joins a registration another scope already holds |
| Every build | returns `Get.find<T>(tag: getIn.tag)` (a lazy dependency is built on the first build) |
| Widget unmounts (`dispose`) | `getIn.dispose()`: gives back this hook's share; `T` is deleted (running `onClose()`) only when the last scope holding it unmounts |

Consequences:

- If another scope (a `GetInWidget` or another hook) already provides `T` (same
  tag), the hook joins it; the instance is deleted when the last holder
  unmounts.
- If `T` was registered with `Get.put`/`Get.lazyPut`, the hook uses it and never
  deletes it.
- The `GetIn` passed on the first build is kept; `GetIn` objects passed on later
  builds are ignored. Creating `GetIn(...)` inline in `build` is therefore safe.
- To have several instances of one type, give each a `tag`.

### Parameters (on `GetIn`)

```dart
useGetIn(GetIn<ChatController>(
  () => ChatController(roomId),
  lazy: false,      // build immediately instead of on first find
  tag: roomId,      // distinguish instances of the same type
));
```

- **builder** — factory returning a new instance.
- **lazy** — default `true`.
- **tag** — optional key suffix.

Several dependencies: call `useGetIn` once per dependency, in dependency order.

```dart
final repo = useGetIn(GetIn<ChatRepository>(() => ChatRepository()));
final chat = useGetIn(GetIn<ChatController>(() => ChatController(repo)));
```

## Testing

```dart
testWidgets('useGetIn registers and disposes', (tester) async {
  await tester.pumpWidget(MaterialApp(
    home: HookBuilder(builder: (context) {
      final c = useGetIn(GetIn<CounterController>(() => CounterController()));
      return Text('${c.state.count}');
    }),
  ));
  expect(Get.isRegistered<CounterController>(), isTrue);

  await tester.pumpWidget(const SizedBox());
  expect(Get.isRegistered<CounterController>(), isFalse);
});
```

Tear down the container between tests with `tearDown(Get.reset)`. See rxget's
[testing guide](https://github.com/sugithGit/rxget/blob/master/packages/rxget/documentation/en_US/testing.md).
