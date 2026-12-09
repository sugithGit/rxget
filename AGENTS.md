# AGENTS.md

Guide for AI coding agents working in this repository, or writing code that
uses rxget.

## Repository layout

| Path | What |
| ---- | ---- |
| `packages/rxget` | Core Flutter package: Rx types, `Obx`/`Obl`/`GetBuilder`/`GetInWidget`, DI container, workers, lifecycle |
| `packages/rxget/documentation/en_US` | In-depth markdown guides (source of truth for package docs) |
| `packages/rxget_annotation` | `@getxState`, `@update` (pure Dart) |
| `packages/rxget_generator` | `source_gen` builder producing `_XState extends GetxState` (pure Dart) |
| `packages/rxget_lint` | Analyzer plugin (`analysis_server_plugin`) with 3 rules + 2 quick fixes |
| `packages/hooks_rxget` | `useGetIn` hook for `flutter_hooks` |
| `examples/counter_example` | Flutter app using the generator |
| `benchmarks/state_management_comparison` | Release-mode macOS app benchmarking rxget vs GetX, Bloc, Riverpod, MobX; results in `results/*.json` feed the website's Benchmarks page and `docs/website/src/components/docs/Metrics.tsx` |
| `docs/website` | Next.js documentation site (`src/app/docs/**/page.tsx`) |

## Commands

```bash
# core package
cd packages/rxget && flutter pub get && flutter test && flutter analyze

# generator / annotation / lint (pure Dart)
cd packages/rxget_generator && dart pub get && dart test
cd packages/rxget_lint && dart pub get && dart analyze && dart test

# hooks
cd packages/hooks_rxget && flutter test

# example app (regenerate *.g.dart first)
cd examples/counter_example && dart run build_runner build --delete-conflicting-outputs && flutter run

# website
cd docs/website && npm install && npm run build   # or: npm run dev

# cross-library benchmarks (keep the app window visible; see its README)
cd benchmarks/state_management_comparison && flutter build macos --release \
  && build/macos/Build/Products/Release/state_management_comparison.app/Contents/MacOS/state_management_comparison
```

`flutter test` may rewrite `packages/rxget/analysis_options.yaml`; do not commit
that change unless intended.

## Rules for changing this repo

- Library behaviour changes need tests in the package's `test/` directory and a
  `CHANGELOG.md` entry.
- Keep three doc surfaces consistent with the code: package `README.md`s,
  `packages/rxget/documentation/en_US/*.md`, and `docs/website`.
- Do not hand-edit `*.g.dart`; regenerate.
- Do not commit `.dart_tool/`, `build/` or `node_modules/`.

## Rules for writing rxget code (summary)

0. **Avoid writing by hand what a tool can generate.** Every state is a
   `@getxState` schema + `dart run build_runner build -d`; never hand-write a
   `GetxState`, its getters or `onClose()`, never edit `*.g.dart`. Hand-write
   only what the generator cannot express (custom `Rx` subtype, `debugLabel`),
   with a comment saying why. Derived values go in an `extension` on the
   generated `_XState`. Why: nothing but the generator guarantees `onClose()`
   closes every `Rx` (the compiler only checks it exists; no lint checks its
   body), and one missed `Rx` is the same leak as in GetX. If the project lacks
   `rxget_annotation` / `rxget_generator` / `build_runner`, add them; if
   `analysis_options.yaml` lacks the `rxget_lint` plugin, ask the user to add it.
1. Every `Rx`/`.obs` is a private `final` field of a private class extending
   `GetxState`, closed in that state's `onClose()`.
2. Controllers are `GetxController<_XState>` with `@override final state = _XState();`
   (never a getter that constructs one).
3. Only controller methods write state (generated setters are public — views
   must still only read).
4. Screens get controllers from `GetInWidget(dependencies: [GetIn<T>(() => T())])`;
   app services use `Get.put(..., permanent: true)` in `main()`.
5. `Obx`/`Obl` callbacks must read a reactive value synchronously.
6. Controllers never navigate or show dialogs — set state, react with `Obl`.
7. GetX routing, `RxController`, `GetView`, `GetX<T>`, `ObxValue`, `StateMixin`, `Bindings`,
   `Get.putAsync`, `Get.create`, `Get.snackbar` do not exist.
8. Tests: `tearDown(Get.reset)` — it closes every created controller
   (permanent included) and clears the container.

Full rules, templates and a mistake catalogue:
[packages/rxget/documentation/en_US/agents.md](packages/rxget/documentation/en_US/agents.md).
