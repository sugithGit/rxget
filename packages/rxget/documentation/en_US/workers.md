# Workers

Workers run a callback when a reactive value changes. They are how a
controller reacts to its own state — persisting a value, debouncing a search,
running something once.

```dart
Worker ever<T>(GetListenable<T> rx, callback, {condition, onError, onDone, cancelOnError});
Worker once<T>(GetListenable<T> rx, callback, {condition, ...});
Worker debounce<T>(GetListenable<T> rx, callback, {Duration? time, ...}); // default 800 ms
Worker interval<T>(GetListenable<T> rx, callback, {Duration time = 1 s, condition, ...});
Worker everAll(List<RxInterface> rxs, callback, {condition, ...});
```

| Worker      | Calls back                                                         |
| ----------- | ------------------------------------------------------------------ |
| `ever`      | on every change (while `condition` holds)                          |
| `once`      | on the first change where `condition` holds, then cancels itself   |
| `debounce`  | with the **last** value, once changes stop for `time`              |
| `interval`  | with the **first** value of a burst, `time` after it; ignores changes during the wait |
| `everAll`   | on every change of any listed value                                |

`condition` may be a `bool` or a `bool Function()`; it is evaluated on each
change.

## Where to create and dispose them

Create workers in `onInit`, dispose them in `onClose`:

```dart
class _SearchState extends GetxState {
  final _query = ''.obs;
  final _results = <String>[].obs;

  String get query => _query.value;
  List<String> get results => _results;

  @override
  void onClose() {
    _query.close();
    _results.close();
  }
}

class SearchController extends GetxController<_SearchState> {
  SearchController(this._api);
  final SearchApi _api;

  @override
  final state = _SearchState();

  late final Workers _workers;

  @override
  void onInit() {
    super.onInit();
    _workers = Workers([
      debounce<String>(state._query, _search,
          time: const Duration(milliseconds: 300)),
      ever<String>(state._query, (q) => debugPrint('query: $q'),
          condition: () => state.query.length > 2),
    ]);
  }

  void onQueryChanged(String q) => state._query.value = q;

  Future<void> _search(String q) async {
    if (isClosed) return; // see "Known issue: pending timers"
    final r = await _api.search(q);
    if (!isClosed) state._results.assignAll(r);
  }

  @override
  void onClose() {
    _workers.dispose();   // before super.onClose() closes the values
    super.onClose();
  }
}
```

`Worker.dispose()` (or calling the worker: `worker()`) cancels it; `disposed`
tells you whether it already was. `Workers([...]).dispose()` disposes a group.

Closing the observed value also ends its stream, but dispose workers
explicitly anyway, so they stop listening as early as possible. Disposing a
worker does not stop other subscribers: a later `listen` or `ever` on the same
value keeps receiving events.

## Known issue: pending timers

Disposing a `debounce` or `interval` worker cancels its subscription but **not
a timer that is already running**. If a change arrived less than `time` before
`dispose()` (or before the controller's `onClose()`), the callback still fires
once, after disposal.

- In production, start the callback with `if (isClosed) return;` (as above),
  so it does nothing on a closed controller.
- In widget tests, `pump` past the delay before the test ends; otherwise Flutter
  fails the test with *"A Timer is still pending"*, even after `Get.delete`.
  See [testing.md](testing.md#debounce-and-interval-with-fake-time).

## Timing

Workers listen to the value's broadcast **stream**, so callbacks run
asynchronously — after the write, in a later microtask (or after the timer for
`debounce`/`interval`). Code right after `rx.value = x` does not yet see the
callback's effects. In tests, see [testing.md](testing.md#workers).

## Workers vs Obl

| Reaction needs…                       | Use |
| ------------------------------------- | --- |
| Only the controller (persist, fetch)  | a worker |
| The widget tree (`context`, navigator, `ScaffoldMessenger`) | `Obl` |

## Debouncer

The utility behind `debounce` is public:

```dart
final d = Debouncer(delay: const Duration(milliseconds: 500));
d(() => save());   // restarts the timer
d.isRunning;
d.cancel();
```

---

See also: [State management](state_management.md) · [Lifecycle](lifecycle.md)
