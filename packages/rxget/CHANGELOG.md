## 2.0.0

Correctness and performance release. Code written for 1.0.0 keeps working
unchanged except for the breaking changes listed first; a backward-compatibility
test suite (`test/compat/`) runs the 1.0.0 API against this version.

### Breaking changes
* **Removed `RxController`.** `GetxController<_State>` is the only controller
  base class. Move the controller's `Rx` fields into a private `GetxState` and
  extend `GetxController<_State>`; its `onClose()` closes them for you. A
  service that only needs `onInit`/`onClose` is a `GetxController<_State>`
  whose state holds the status it exposes; a service with no lifecycle is a
  plain class.
* **Removed `debounce`, `interval` and `Debouncer`.** Build the behaviour on
  `ever` with a `Timer` (cancel the timer where you dispose the worker); see
  `documentation/en_US/workers.md`.
* `GetxController.onClose()` now disposes the controller's listeners, and
  `update()` after close is a no-op. Code that called `update()` on a closed
  controller and expected widgets to rebuild was relying on a leak.
* Scoped (`GetInWidget`) controllers are reference-counted: the instance is
  deleted when the *last* widget using it unmounts, not when the first one
  that registered it does.

### Fixed
* `RxnDouble - x` added `x` instead of subtracting it.
* `list.assign(x)` / `list.assignAll(xs)` on a plain (non-Rx) `List` appended
  instead of replacing the contents; they now clear first, as the `Set`/`Map`
  versions and `RxList` already did.
* A lazy global `Binder` (the default when `Binder` is used directly) built
  its controller outside the container: `Get.find` then created a second
  instance, the widget's controller never got `onInit`, and it was never
  closed on unmount. The widget now resolves the registered instance.
* `RxMap.assignAll(other)` notified listeners twice for one replacement; it now
  notifies once.
* Writing to reactive state while Flutter is building (another widget's
  `build`, `initState`, `didChangeDependencies`, `LayoutBuilder`, lazy list
  items, a controller's `onInit`/`onClose` during mount/unmount) no longer
  throws "markNeedsBuild() called during build" for `GetBuilder`; the update
  is applied right after the frame, as it already was for `Obx`.
* `rx.toJson()` / `jsonEncode` crashed for primitive values (`5.obs`) with a
  `NoSuchMethodError`. JSON-native values are now returned as-is; other types
  use their `toJson()`, or throw an `UnsupportedError` naming the type.
* `Service? s = Get.find();` (any nullable type argument, including
  `useGetIn` assigned to a nullable variable) threw "not found". Nullable
  lookups now resolve to the non-nullable registration.
* Scoped controllers are now reference-counted. Opening the same page twice
  shares the controller the first page created; it is destroyed when the
  last page using it closes, in any order. Previously, removing the first page
  while the second was still open (`pushReplacement`, `removeUntil`) closed the
  controller under the live second page. Instances registered with
  `Get.put`/`Get.lazyPut` are never deleted by a `GetInWidget`.
* `GetInWidget` leaked its dependencies when its parent rebuilt: `dispose` read
  the *new* `GetIn` objects (which never registered anything) and deleted
  nothing. It now disposes exactly what it registered, in reverse order.
* After a worker (`ever`, `once`) or any `listen`
  subscription was cancelled, later `listen`/`ever` calls on the same variable
  never received events. The stream bridge is now re-attached on every new
  subscriber.
* `bindStream` called outside an `Obx` build (e.g. in `onInit`) never cancelled
  its subscription. It is now cancelled when the variable is closed.
* `Get.resetInstance()` / `Get.reset()` cleared the registry without calling
  `onClose()`, leaking workers, streams and Rx variables between tests.
* Registry keys were `"$Type$tag"`, so `Foo` tagged `"Bar"` collided with a
  type named `FooBar`. Keys are now `(Type, tag)` records.
* `rx.trigger(v)` with an unchanged value did not rebuild `Obx`/`GetBuilder`;
  `rx.update((m) => m..field = x)` did not notify after the first in-place
  mutation. Both now always notify.
* Writing to an Rx inside an `Obx` builder subscribed that `Obx` to the
  variable it wrote.
* `onReady()` ran one frame after `onClose()` when a controller was deleted
  before the next frame.
* `GetBuilder` whose `id` changed kept listening to the old id.
* A second `close()` on an Rx now reports "was closed twice" instead of
  "was used after being closed".

### Improved
* Lower memory and faster writes, with unchanged behaviour (release build,
  Apple M4, `benchmarks/state_management_comparison`, rxget vs GetX 4.7.3):
  heap per state with an `ever` listener 818 → 258 bytes (GetX 626, Bloc
  306); create 100k states + listeners 37.8 → ~14 ms (GetX ~42); dispose
  15.2 → ~11 ms (GetX ~47); 1M writes 18.3 → ~11.6 ms (GetX ~10.4; the
  remaining gap is the 1.0.0 microtask delivery that workers keep).
  How: the first listener is stored inline (no list until there are two),
  debug-only and stream-only fields move into objects allocated on first
  use, a write does one disposal check and one comparison, and an `ever`
  worker is a single object instead of a chain of closures.
* Workers (`ever`, `everAll`, `once`) subscribe directly to the variable
  instead of going through a stream: ~32× faster per change. Delivery timing
  is unchanged from 1.0.0 — the value is captured at the write and the
  callback runs in a microtask afterwards, in order, in the zone the worker
  was created in; a throwing callback reports to that zone and later changes
  are still delivered. Passing `onError`/`onDone` keeps the stream-based path.
* `Obx` and `GetBuilder` share one rebuild rule: outside a frame they mark
  themselves dirty immediately (like `setState`, no microtask); during a build
  the rebuild is deferred to the end of the frame. `controller.update()` called
  while another widget builds no longer throws "markNeedsBuild() called during
  build" for `GetBuilder`.
* A closed `GetxController` releases all its widget listeners, and `update()`
  after close is a no-op instead of notifying stale listeners.
* `rx.refresh()` is public on Rx types (no `invalid_use_of_protected_member`
  warning) for publishing in-place mutations; it is a no-op after `close()`.
  `rx.untrackedValue` reads a value without subscribing the building widget.
* Informational DI logs are skipped entirely when `Get.isLogEnable` is false
  (release builds), so `put`/`delete` no longer build log strings: ~2.5×
  faster put/delete cycles. Error-level logs are unchanged.
* `Get.find` does one hash lookup and builds no strings (~17× faster in a
  micro-benchmark).
* `Obx` rebuilds skip re-checking subscriptions that already exist (~2.4×
  faster when many `Obx` widgets observe one variable).
* Reactive variables no longer carry the grouped-listener fields that only
  `GetxController.update([ids])` uses; `ListNotifier.dispose()` now releases
  both single and grouped listeners.
* Clearer errors: `Get.find` on a missing type says how to register it;
  `GetBuilder<T>` with no registered controller and no `init` throws a
  `FlutterError` explaining the fix instead of a type cast error; `Get.put`
  on an already registered type logs (debug only) that the new instance was
  ignored.
* "Not registered" lookups from `isPrepared` no longer log as errors.

### Documentation

* Rewrote the README and the guides in `documentation/en_US` for the current
  API: `philosophy.md`, `state_management.md`, `widgets.md`, `workers.md`,
  `dependency_management.md`, `lifecycle.md`, `testing.md`,
  `migration_from_getx.md`, and `agents.md` (rules and templates for AI coding
  agents). The old guides described GetX APIs that rxget does not have.
* Fixed the example controller, which built a new state object on every
  `state` access.

### Deprecated
* `clearRouteBindings` on `reset`/`resetInstance` (it never had an effect).
* The `key:` string parameter on `delete`/`reload` (still works; use the type
  argument and `tag`).
* Removed the internal `firstRebuild`/`sentToStream` fields from Rx types.

## 1.0.0

* Release of the rxget package with the public API and dependency metadata aligned for pub.dev publication.
* Includes the updated state management API, DI lifecycle fixes, and generator-compatible package setup.

* Improved: the "used after close" error on a reactive variable now names the variable, the line it was declared on and the line that closed it, instead of only reporting `A RxInt was used after being disposed`. No new errors are thrown — only the existing ones say more.
* Added: `RxLifecycleDebug` to control that debug-only tracking — `captureStackTraces` (on by default in debug builds) and `stackFrameCount`.
* Added: `debugLabel` on reactive objects, for naming a variable in those error messages.

### Removed

The widget surface is now four widgets: `Obx`, `Obl`, `GetBuilder` and
`GetInWidget`. Everything below was a thin wrapper over one of those, or did
not work at all.

* Removed `GetView<T>` and `GetWidget<S>`. `Get.find` takes no `BuildContext`,
  so a plain `StatelessWidget` that resolves the controller in `build` does the
  same job with no base class.
* Removed the `GetX<T>` widget. Use `GetInWidget` for the lifetime and `Obx`
  for the rebuild.
* Removed `ObxValue<T>` and `Observer`. `Obx` covers both — the enclosing
  `build` already has the `BuildContext` that `Observer` passed along.
* Removed `ValueBuilder<T>` (a `setState` wrapper with no reactive content) and
  `MixinBuilder<T>` (a `GetBuilder` wrapping an `Obx`).
* Removed `Bind`, `Binds` and `Bind.of`. `GetInWidget` covers scoping;
  `GetBuilder` now resolves its controller through a private helper.
* Removed `GetWidgetCache`, `WidgetCache` and `GetWidgetCacheElement`, which
  existed only to support `GetWidget`.
* Removed `StateController<T>`, `SuperController<T>`, `FullLifeCycleController`
  and `FullLifeCycleMixin`. **None of these could be constructed:** they
  extended the bare `GetxController`, which resolves to
  `GetxController<GetxState>`, so the private-state assertion rejected them in
  every debug build. Use `GetxController<_State>` with Flutter's own
  `WidgetsBindingObserver` instead.
* Removed `ScrollMixin` and the ticker mixins
  (`GetSingleTickerProviderStateMixin`, `GetTickerProviderStateMixin`) — a
  `ScrollController` helper and animation plumbing, neither of which is state
  management.
* Removed `StateMixin<T>`, `GetStatus<T>` and its five subclasses
  (`LoadingStatus`, `SuccessStatus`, `ErrorStatus`, `EmptyStatus`,
  `CustomStatus`), `StatusDataExt`, `futurize()` and `StateMixin.obx()`. Model
  loading and errors with ordinary reactive fields — a `bool` and a nullable
  `String` say the same thing without a status union to learn. This also
  removes the package's last third-party dependency: **rxget now depends on
  nothing but the Flutter SDK.**
* Removed `Value<T>` and `GetNotifier<T>`, which had no users.
* Removed `MiniStream`, `FastList` and the rest of `get_rx/src/rx_stream/`, an
  unused GetX carry-over.
* Removed the unused `ListNotifierGroup` alias and the orphan typedefs
  `ValueUpdater`, `OnData`, `Callback`, `AsyncInstanceBuilderCallback`,
  `ValueBuilderBuilder` and `ValueBuilderUpdateCallback`. `Get.putAsync` and
  `Get.create` never existed; `AsyncInstanceBuilderCallback` was left over from
  one of them.

`RxController`, the `Rx` types, workers, the lifecycle and the DI container are
unchanged.

### Fixed

* `ObxError` is now the class that is actually thrown. Two different
  `ObxError` classes existed: the one `Notifier` throws lives in
  `list_notifier.dart`, which was exported `show RxLifecycleDebug` and so kept
  it private, while the `ObxError` reachable from `package:rxget/rxget.dart`
  was an unrelated dead class in `rx_interface.dart`. Catching `ObxError` by
  name could never match. The dead class is gone and the real one is exported.

### Performance and memory

* Fixed: an `Obx`, `Obl` or `GetX` now unsubscribes from reactive variables its latest build did not read. Previously a reactive widget kept every subscription it had ever made, holding a strong reference to each variable it had once touched — so a widget rebound to new data (a recycled list row, a branch behind a flag) leaked the old variables and rebuilt on changes it no longer displayed.
* Fixed: unmounting a reactive widget whose observed variable had already been closed threw `A RxInt was used after being closed`. Disposing a controller before its widget left the tree is normal, and no longer errors.
* Fixed: a build that throws inside a reactive widget no longer leaves the reactive scope open, which previously let reads from unrelated widgets attach themselves to the failed widget's scope.
* Improved: notifying a reactive variable with no listeners, or exactly one, no longer allocates a copy of the listener list. These are the two common cases; the multi-listener path still copies, because a listener may add or remove listeners while being notified.
* Improved: listener groups (`update([ids])`) allocate their map on first use instead of one `HashMap` per controller, and a `ListNotifier` captures one debug stack trace instead of two, rather than one per mixin.
* Improved: a burst of writes schedules one rebuild microtask instead of one per write, and a rebuild scheduled just before unmount no longer runs against a defunct element. This reduces scheduling churn; it does not change the number of rebuilds, since Flutter already coalesces `markNeedsBuild` on a dirty element.
* Improved: repeated reads of the same variable within one build are now a hash lookup rather than a scan of that variable's listener list.

  Measured throughput on these paths is unchanged within noise (Apple M4, debug JIT, 20 warmed rounds). The allocation and lifetime changes above are about memory and correctness; treat them as such rather than as a speed-up.

## 0.1.3

* Fixed: Added `_isRegistered` guard to `GetIn` to prevent accidental disposal of shared dependencies when navigating back and forth between pages.
* Added comprehensive unit tests for `GetIn` registration and deletion lifecycle (`get_in_registered_guard_test.dart`).

## 0.1.2

* Added comprehensive API documentation comments across all public APIs.
* Added counter app example project (`example/`) for pub.dev scoring.
* Introduced `GetxState` base class and `GetxController<T>` with typed state pattern.
* Updated `README.md` with rxget architecture overview and `GetInWidget` usage.
* Updated LICENSE copyright.

## 0.1.1

* Remove `flutter_web_plugins` and `web` dependencies from `pubspec.yaml`.
* Update library documentation and structure.

## [0.1.0+3]

* Initial release of rxget.
* Forked from GetX, focusing on state management and dependency injection.
* Removed routing and other non-core features.
