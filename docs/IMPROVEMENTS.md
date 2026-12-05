# rxget — correctness, performance & cleanup review

Status as of 2026-12-05. Covers `packages/rxget` (the core); the companion
packages (`hooks_rxget`, `rxget_annotation`, `rxget_generator`, `rxget_lint`)
were checked only for compatibility.

Every fix below has a regression test in
`packages/rxget/test/regression/core_fixes_test.dart` that fails on the old
code and passes on the new.

---

## 1. Bugs fixed

| Area | Bug | Impact | Fix |
|---|---|---|---|
| DI | `GetInWidget.dispose` iterated `widget.dependencies`, i.e. the **latest** widget's `GetIn` objects. A parent rebuild creates new `GetIn`s that never registered anything, so nothing was deleted. | Every scoped controller leaked (and `onClose` never ran) as soon as the page's parent rebuilt once. | State captures the registered list in `initState`, disposes that list in reverse order. Debug assert if `dependencies` change after mount. |
| DI | Registry key was `"$Type$tag"`. | `Foo` + tag `"Bar"` collided with type `FooBar`. | Key is the record `(Type, String?)`. |
| DI | `resetInstance()` / `reset()` cleared the map without calling `onDelete`. | Controllers' workers, streams and Rx leaked between tests. | Calls `onDelete()` on every created lifecycle instance, newest first. |
| DI | `onReady()` was scheduled for the next frame unconditionally. | A controller deleted before that frame got `onReady` after `onClose`. | Guarded with `isClosed`. |
| Rx | The stream bridge was attached once and removed on the first `onCancel`, but the `StreamController` was kept. | After any worker/`listen` was cancelled, every later `ever`/`listen` on that variable silently received nothing. | Attach on `onListen`, detach on `onCancel` — re-attaches for each new subscriber. Also means no stream work happens while nobody listens. |
| Rx | `bindStream` only cancelled its subscription via an enclosing `Obx` scope. | Binding in `onInit` leaked the source subscription forever. | Subscriptions are stored and cancelled in `close()`. |
| Rx | The setter compared with `value` (a *tracked* read). | Writing to an Rx inside an `Obx` builder subscribed the `Obx` to it → extra rebuilds / loops. | Compare with the untracked value. |
| Rx | `trigger(v)` only pushed to the stream; `update(fn)` relied on equality. | `trigger` never rebuilt `Obx`/`GetBuilder`; in-place model mutations via `update` were swallowed after the first. | Both always notify (`setValueAndNotify`). Dead `firstRebuild`/`sentToStream` fields removed. |
| GetBuilder | `BindElement.update` re-subscribed *before* `super.update` (old id) and only for locally created controllers. | A `GetBuilder` whose `id` changed kept listening to the old id. | Re-subscribe after `super.update` whenever a controller exists. |
| Notifier | `ListNotifierGroupMixin.dispose` didn't chain to the single-listener `dispose`. `ListNotifierSingle` extended the full `ListNotifier`. | `ListNotifier.dispose()` left single listeners alive; every Rx carried 3 unused fields. | Group mixin is now `on ListNotifierSingleMixin` and calls `super.dispose()`; `ListNotifierSingle = Listenable with ListNotifierSingleMixin`. |

## 2. Error messages improved

- `Get.find` on a missing type: says which type/tag and the three ways to register it.
- `GetBuilder<T>` with nothing registered and no `init`: a `FlutterError` with summary + hint (was a cryptic `Null is not a subtype of T` cast error).
- `Get.put<T>` when `T` is already registered: debug-only log that the new instance was **ignored** (this silently dropped objects before; their `onClose` never ran).
- Second `close()` on an Rx: "was closed twice" (was "used after being closed").
- `isPrepared`/`reload` on a missing type no longer log at error level.

## 3. Performance

Measured with `flutter test` (debug JIT, so relative numbers matter):

| Scenario | Before | After |
|---|---|---|
| 4M × `Get.find` (2 types, one tagged) | 1742 ms | 100 ms (~17×) |
| 2000 `Obx` observing one Rx, 30 updates | 2734 ms | 1132 ms (~2.4×) |

What changed:
- `find`: one hash lookup on a record key; no `toString()`/concatenation, no repeated `containsKey` + `[]` + `!` lookups.
- `Notifier.read`: if the scope already observed this notifier in its previous pass it is still subscribed, so the O(n) `containsListener` scan is skipped. That scan was O(N) per widget per rebuild when N widgets observe one variable (O(N²) overall).
- Rx objects are smaller (no group-listener fields) and do no stream work unless someone listens.

## 4. DI — recommended next steps (not implemented, need a decision)

1. **Real scoping.** `GetInWidget` registers into the single global map. Two live instances of the same page (e.g. product page → related product page) share one controller, because the second `GetInWidget` sees it registered and skips. Options: (a) an `InheritedWidget`-backed lookup (`context.find<T>()`) that resolves the nearest scope first, falling back to the global map; (b) auto-tagging per `GetInWidget`. (a) is the clean fix.
2. **Cycle detection.** `lazyPut(() => A(find<B>()))` + `lazyPut(() => B(find<A>()))` overflows the stack. Track "currently resolving" keys in debug and throw a readable `A → B → A` error.
3. **Decide on `put` duplicates.** Today it silently returns the existing instance (now logged in debug). Throwing in debug, or replacing, are both more honest.
4. **Remove routing-era machinery** in `extension_instance.dart`: `markAsDirty` / `isDirty` / `lateRemove` (only ever used by GetX's router), `SmartManagement` (`onlyBuilder` is read nowhere; `keepFactory` only changes the `fenix` default), `spawn` + `Binder.create` + `InstanceCreateBuilderCallback`.
5. **Dispose `GetxController`'s notifier** on `onDelete` so lingering `GetBuilder` references are released, and make `update()` a no-op after close.

## 5. State management — remaining known issues

- `Rx ==` / `hashCode` delegate to the *current value*: they register a read, and an Rx's hash changes when its value does (breaks `Set<Rx>`/`Map<Rx, …>`). Changing this is breaking; consider for 2.0.
- `refresh()` is `@protected`, but `rxList[i].field = x; rxList.refresh();` is the standard way to publish an in-place element mutation. Consider making it public on Rx types.
- `GetBuilder` calls `markNeedsBuild` synchronously while `Obx` defers via a microtask — calling `controller.update()` during a build asserts for `GetBuilder` only.
- Writes after `close()` are silently ignored (deliberate, for late async results). A debug-only log would surface real bugs without crashing.
- `extension RxTnew on Object { Rx<T> obs<T>() }` overlaps `.obs` and is effectively unreachable for most types. Remove.
- `GetxController`'s "state class must be private" check uses `T.toString().startsWith('_')`, which is fragile (generic/minified names). `rxget_lint` already enforces this; the runtime assert can go.

## 6. Unrelated things to remove

**Done in this change (untracked, files left on disk):**
- 46 committed `.dart_tool/` files (~141 MB of build caches/AOT snapshots) and `.DS_Store`. Added a root `.gitignore`.

**Recommended (repo):**
| Path | Why |
|---|---|
| `extensions/` | Only an empty `README.md`. |
| `docs/README.md` | Empty. |
| `packages/rxget/.github/` | GitHub only reads the root `.github/`; these workflows/templates never run. Move `workflows/main.yml` to the root if wanted. |
| `.github/ PULL_REQUEST_TEMPLATE.md` | Filename starts with a space → GitHub ignores it. Rename. |
| `.github/ISSUE_TEPMPLATE/` | Typo → GitHub ignores it. Rename to `ISSUE_TEMPLATE`. |
| `packages/rxget/_config.yml` | Jekyll config; nothing uses GitHub Pages here. |
| `packages/rxget/Makefile` | App-oriented (`flutter run`, `build_runner`) — rxget runs neither. |
| `packages/*/pubspec.lock` (annotation, generator, lint) | Libraries shouldn't commit lockfiles. |
| `bricks/get_controller/` | Unconfigured Mason template ("A new brick created with the Mason CLI"); duplicates what `rxget_generator` does. Keep only if you'll publish it. |

**Recommended (public API — breaking, batch into a major version):**
| Symbol | Why |
|---|---|
| `get_utils` (`Get.toEnd`, `Get.asap`) | Event-loop helpers, unrelated to state/DI. |
| `Engine` | One-line wrapper over `WidgetsFlutterBinding.ensureInitialized()`. |
| `SmartManagement`, `Get.smartManagement` | See §4.4. |
| `reset(clearRouteBindings:)` | Deprecated now; no routes in rxget. |
| `markAsDirty`, `spawn`, `Binder.create`, `InstanceCreateBuilderCallback` | Routing/legacy leftovers (§4.4). |
| `RxTnew.obs<T>()` | See §5. |
| `delete(key:)`, `reload(key:)` | Deprecated now; internal string keys no longer exist. |
