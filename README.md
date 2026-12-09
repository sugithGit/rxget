# rxget

[![pub](https://img.shields.io/pub/v/rxget?label=pub&color=blue)](https://pub.dev/packages/rxget)
[![GitHub Stars](https://img.shields.io/github/stars/sugithGit/rxget?style=social)](https://github.com/sugithGit/rxget)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](https://opensource.org/licenses/MIT)

**Reactive state management and dependency injection for Flutter — a fork of
GetX that keeps only reactivity and DI, and makes state ownership and disposal
explicit.**

No routing, no dialogs, no HTTP client, no translations. The core package
depends on nothing but the Flutter SDK.

## Why rxget

- **State is owned.** Every reactive value lives in a private `GetxState`,
  owned by one controller — the only code that can write it.
- **Disposal is structural.** `GetxState.onClose()` is abstract and is called by
  the controller; `GetInWidget` scopes share one controller and delete it when the
  last of them goes away.
- **Lifetimes follow the widget tree**, so they work with any router.
- **The rules are enforced** by a runtime assertion, lint rules and a code
  generator — not by a style guide. Use the generator and the lint plugin:
  without them nothing checks that every `Rx` is closed, and a forgotten
  `close()` leaks just as it does in GetX
  ([why](packages/rxget/README.md#recommended-setup-generator--lints)).
- **Familiar.** `.obs`, `Obx`, `GetBuilder`, `Get.put`/`Get.find`, workers and
  `onInit`/`onClose` work as they do in GetX.
- **Measured, not claimed.** In a release-mode comparison against GetX, Bloc,
  Riverpod and MobX, rxget uses the least memory per reactive value (258 bytes)
  and creates state fastest, its `Get.find` is ~30× faster than GetX's, its
  notifications are 4–49× faster than Bloc, Riverpod and MobX, and it adds no
  packages beyond the Flutter SDK. GetX still leads raw notification speed by
  about 1 ns per write. Full table:
  [packages/rxget/README.md#performance](packages/rxget/README.md#performance).

## Packages

| Package | Version | What it is |
| ------- | ------- | ---------- |
| [`rxget`](packages/rxget) | [![pub](https://img.shields.io/pub/v/rxget)](https://pub.dev/packages/rxget) | Reactive state, widgets (`Obx`, `Obl`, `GetBuilder`, `GetInWidget`), DI container |
| [`rxget_annotation`](packages/rxget_annotation) | [![pub](https://img.shields.io/pub/v/rxget_annotation)](https://pub.dev/packages/rxget_annotation) | `@getxState` / `@update` annotations |
| [`rxget_generator`](packages/rxget_generator) | [![pub](https://img.shields.io/pub/v/rxget_generator)](https://pub.dev/packages/rxget_generator) | Generates `GetxState` classes (fields, getters, setters, `onClose`) |
| [`rxget_lint`](packages/rxget_lint) | not on pub.dev yet | Analyzer plugin: three rules enforcing the architecture |
| [`hooks_rxget`](packages/hooks_rxget) | [![pub](https://img.shields.io/pub/v/hooks_rxget)](https://pub.dev/packages/hooks_rxget) | `useGetIn` for `flutter_hooks` |

## Quick start

```yaml
dependencies:
  rxget: ^2.0.0
  rxget_annotation: ^0.0.2

dev_dependencies:
  build_runner: ^2.17.1
  rxget_generator: ^1.0.3
```

```dart
import 'package:flutter/material.dart';
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'main.g.dart'; // dart run build_runner build -d

// 1. State: a schema. The generator writes the private _CounterState with a
//    private Rx, a getter, and an onClose() that closes it.
@getxState
class CounterState {
  CounterState({this.count = 0});
  int count;
}

// 2. Controller: the only writer.
class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++;
}

// 3. Scope: the controller lives as long as this subtree.
void main() => runApp(MaterialApp(
      home: GetInWidget(
        dependencies: [GetIn<CounterController>(() => CounterController())],
        child: const CounterView(),
      ),
    ));

// 4. View: reads a plain int; only the Text rebuilds.
class CounterView extends StatelessWidget {
  const CounterView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<CounterController>();
    return Scaffold(
      body: Center(child: Obx(() => Text('${c.state.count}'))),
      floatingActionButton: FloatingActionButton(
        onPressed: c.increment,
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

## Documentation

- Package guide: [packages/rxget/README.md](packages/rxget/README.md)
- In-depth guides: [packages/rxget/documentation/en_US](packages/rxget/documentation/en_US)
  — [philosophy](packages/rxget/documentation/en_US/philosophy.md),
  [state management](packages/rxget/documentation/en_US/state_management.md),
  [widgets](packages/rxget/documentation/en_US/widgets.md),
  [workers](packages/rxget/documentation/en_US/workers.md),
  [dependency management](packages/rxget/documentation/en_US/dependency_management.md),
  [lifecycle](packages/rxget/documentation/en_US/lifecycle.md),
  [testing](packages/rxget/documentation/en_US/testing.md),
  [migrating from GetX](packages/rxget/documentation/en_US/migration_from_getx.md),
  [for AI agents](packages/rxget/documentation/en_US/agents.md)
- Documentation website (Next.js): [docs/website](docs/website) — `npm install && npm run dev`
- Examples: [examples/counter_example](examples/counter_example) (with code generation),
  [packages/rxget/example](packages/rxget/example)

## For AI coding agents

Start with [AGENTS.md](AGENTS.md) (repository guide) and
[agents.md](packages/rxget/documentation/en_US/agents.md) (rules and templates
for writing rxget code).

## Contributing

Issues and pull requests are welcome. Run `flutter test` in the package you
change, and keep the docs in `packages/*/README.md`,
`packages/rxget/documentation` and `docs/website` in sync with API changes.

## License

MIT — see [LICENSE](packages/rxget/LICENSE).
