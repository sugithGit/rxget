# Workers

Workers run a callback when a reactive value changes. They are how a
controller reacts to its own state — persisting a value, refetching, running
something once.

```dart
Worker ever<T>(GetListenable<T> rx, callback, {condition, onError, onDone, cancelOnError});
Worker once<T>(GetListenable<T> rx, callback, {condition, onError, onDone, cancelOnError});
Worker everAll(List<RxInterface> rxs, callback, {condition, onError, onDone, cancelOnError});
```

| Worker      | Calls back                                                       |
| ----------- | ---------------------------------------------------------------- |
| `ever`      | on every change (while `condition` holds)                        |
| `once`      | on the first change where `condition` holds, then cancels itself |
| `everAll`   | on every change of any listed value                              |

`condition` may be a `bool` or a `bool Function()`; it is evaluated each time a
callback is due (in the microtask after the write, not at the write itself).

> `debounce`, `interval` and `Debouncer` were removed. Build them from `ever`
> and a `Timer` — see [Debounce and throttle](#debounce-and-throttle).

- [Where to create and dispose them](#where-to-create-and-dispose-them)
- [Timing](#timing)
- [Debounce and throttle](#debounce-and-throttle)
- [Workers vs Obl](#workers-vs-obl)

---

## Where to create and dispose them

Create workers in `onInit`, dispose them in `onClose`:

```dart
class _CartState extends GetxState {
  final _items = <Item>[].obs;
  final _coupon = Rxn<String>();

  List<Item> get items => _items;
  String? get coupon => _coupon.value;

  @override
  void onClose() {
    _items.close();
    _coupon.close();
  }
}

class CartController extends GetxController<_CartState> {
  CartController(this._storage);
  final CartStorage _storage;

  @override
  final state = _CartState();

  late final Workers _workers;

  @override
  void onInit() {
    super.onInit();
    _workers = Workers([
      ever<List<Item>>(state._items, _storage.save),
      once<String?>(state._coupon, (_) => debugPrint('first coupon applied'),
          condition: () => state.coupon != null),
    ]);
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
Disposing one worker does not affect other subscribers: a later `listen` or
`ever` on the same value keeps receiving events.

## Timing

Worker callbacks are **asynchronous**: they run in a microtask after the write,
not inside it. Code right after `rx.value = x` does not yet see the callback's
effects.

```dart
final count = 0.obs;
final seen = <int>[];
ever<int>(count, seen.add);

count.value = 1;
print(seen); // []
await Future<void>.delayed(Duration.zero);
print(seen); // [1]
```

- Every distinct write is delivered, in order: writing `2` then `3` calls the
  callback with `2`, then `3`.
- Writing an equal value does not notify, so the callback does not run.
- `rx.refresh()`, `rx.trigger(v)` and `rx.update(fn)` always notify and fire
  workers the same way (asynchronously).
- `rx.listen(...)` and `rx.stream` are asynchronous too.

## Debounce and throttle

Combine `ever` with a `Timer` that the controller owns and cancels in
`onClose()`. Nothing is left running after the controller is deleted.

**Debounce** — act on the last value once changes stop for 300 ms:

```dart
class SearchController extends GetxController<_SearchState> {
  SearchController(this._api);
  final SearchApi _api;

  @override
  final state = _SearchState();

  late final Worker _worker;
  Timer? _debounce;

  @override
  void onInit() {
    super.onInit();
    _worker = ever<String>(state._query, (q) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () => _search(q));
    });
  }

  void onQueryChanged(String q) => state._query.value = q;

  Future<void> _search(String q) async {
    final results = await _api.search(q);
    if (!isClosed) state._results.assignAll(results);
  }

  @override
  void onClose() {
    _worker.dispose();
    _debounce?.cancel();
    super.onClose();
  }
}
```

**Throttle / interval** — act at most once per second, ignoring changes while
the timer runs:

```dart
late final Worker _worker;
Timer? _throttle;

@override
void onInit() {
  super.onInit();
  _worker = ever<int>(state._position, (p) {
    if (_throttle?.isActive ?? false) return;   // ignore changes during the wait
    _throttle = Timer(const Duration(seconds: 1), () => _report(state.position));
  });
}

@override
void onClose() {
  _worker.dispose();
  _throttle?.cancel();
  super.onClose();
}
```

Testing these: advance fake time with `tester.pump(duration)` in a widget test
or `async.elapse(duration)` with `fake_async` — see
[testing.md](testing.md#timers-debounce-and-throttle).

## Workers vs Obl

| Reaction needs…                       | Use |
| ------------------------------------- | --- |
| Only the controller (persist, fetch)  | a worker |
| The widget tree (`context`, navigator, `ScaffoldMessenger`) | `Obl` |

---

See also: [State management](state_management.md) · [Lifecycle](lifecycle.md)
