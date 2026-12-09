# Lifecycle

Every `GetxController` mixes in `GetLifeCycleMixin`, which gives it three
hooks and two flags.

```
 constructed ──▶ onInit() ──(next frame)──▶ onReady() ──▶ ... ──▶ onClose()
                 initialized = true                              isClosed = true
```

| Hook        | When                                                     | Use it for |
| ----------- | -------------------------------------------------------- | ---------- |
| `onInit()`  | The first time the container hands the instance out (`Get.put`, first `Get.find` of a lazy registration, `GetIn(lazy: false)` registering) | Start work: fetches, workers, subscriptions |
| `onReady()` | One frame after `onInit()` (scheduled with `addPostFrameCallback`); skipped if the instance was closed before that frame | Work that needs a laid-out frame |
| `onClose()` | When the instance is deleted (`Get.delete`, `GetInWidget` unmount, `replace`, `reload`) | Dispose: workers, subscriptions, `TextEditingController`s, timers |

Flags: `initialized` (set once `onInit` returns), `isClosed` (set just before
`onClose` runs, so it is already `true` inside `onClose`).

## Rules

- Call `super.onInit()` (it schedules `onReady`) and `super.onClose()` (on a
  `GetxController` it closes `state`). Both are `@mustCallSuper`.
- `onInit` and `onClose` run at most once per instance — `onStart()` and
  `onDelete()` guard against repeats.
- `onInit`, `onReady` and `onClose` are synchronous hooks. Start async work from
  them, but do not rely on the container awaiting it.
- After an `await`, check `isClosed` before touching anything other than state
  (writes to closed `Rx` values are ignored; other side effects are not).
- Cancel every `Timer` the controller started in `onClose()`, so nothing runs
  after the controller is gone.

```dart
class SearchController extends GetxController<_SearchState> {
  SearchController(this._api);
  final SearchApi _api;

  @override
  final state = _SearchState();

  late final Worker _queryWorker;
  Timer? _debounce;
  final queryField = TextEditingController();

  @override
  void onInit() {
    super.onInit();
    // Debounce: run the search 300 ms after the last keystroke.
    _queryWorker = ever<String>(state._query, (q) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () => _search(q));
    });
  }

  @override
  void onReady() {
    // first frame is on screen
  }

  Future<void> _search(String q) async {
    final results = await _api.search(q);
    if (isClosed) return;
    state._results.assignAll(results);
  }

  void onQueryChanged(String q) => state._query.value = q;

  @override
  void onClose() {
    _queryWorker.dispose();
    _debounce?.cancel();
    queryField.dispose();
    super.onClose(); // closes state
  }
}
```

## What triggers each hook

| Action                                   | onInit            | onClose |
| ---------------------------------------- | ----------------- | ------- |
| `Get.put(c)`                             | immediately       | — |
| `Get.lazyPut(() => c)`                   | on first `find`   | — |
| `Get.spawn(() => c)`                     | on every `find` (new instance) | never by the container |
| `GetIn(() => c)` (lazy)                  | on first `find`   | when the last `GetInWidget` sharing `c` unmounts |
| `GetIn(() => c, lazy: false)`            | in `GetInWidget.initState` | when the last `GetInWidget` sharing `c` unmounts |
| `GetBuilder(init: c)` (not registered)   | on first build    | when it unmounts, if `autoRemove` (default) |
| `Get.delete<C>()`                        | —                 | yes |
| `Get.deleteAll(force: true)`             | —                 | yes, for every instance |
| `Get.replace(c2)`                         | new instance: immediately | old instance: yes |
| `Get.lazyReplace` / `Get.reload`         | new instance: on next find (`reload` of a `Get.put` registration hands back the same, closed instance) | old instance: yes |
| `Get.reloadAll()`                        | new instance: on next find (factory registrations only) | **no** — instances are dropped without closing |
| `Get.reset()` / `Get.resetInstance()`    | —                 | yes, for every created instance (permanent included), then the registry is cleared |

## onReady and tests

`onReady` needs a frame. In a widget test it runs after the first
`tester.pumpWidget`; in a plain `test()` no frame is drawn and it never runs.
A controller closed before its first frame never gets `onReady()`.
Test `onReady` logic with `testWidgets`, or move it into a public method you
can call directly.

## Controllers as Flutter observers

The removed `SuperController` / `FullLifeCycleController` are replaced by
Flutter's own `WidgetsBindingObserver`:

```dart
class PlayerController extends GetxController<_PlayerState>
    with WidgetsBindingObserver {
  @override
  final state = _PlayerState();

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) pause();
  }

  void pause() => state._playing.value = false;

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }
}
```

## GetxState has one hook

`GetxState.onClose()` is abstract and is called by the owning controller's
`onClose()`. Close every `Rx` the state declares there — and nothing else should
close them.

---

See also: [Dependency management](dependency_management.md) · [Testing](testing.md)
