# State-management comparison benchmark

Runs the same scenarios on **rxget, GetX, Bloc, Riverpod and MobX** in a
release-mode Flutter macOS app and prints one `BENCH {...}` JSON line.

Results: [`results/2026-12-06-macos-m4.json`](results/2026-12-06-macos-m4.json)
(current). [`results/2026-12-05-macos-m4.json`](results/2026-12-05-macos-m4.json)
is the earlier run, before rxget's memory and write-path optimisations.
They're written up on the website at `/docs/benchmarks`.

## Run it

```bash
cd benchmarks/state_management_comparison
flutter pub get

# Timings (release)
flutter build macos --release
build/macos/Build/Products/Release/state_management_comparison.app/Contents/MacOS/state_management_comparison

# Heap per state object (profile build: needs the VM service to force GC)
flutter build macos --profile --dart-define=MODE=memory
build/macos/Build/Products/Profile/state_management_comparison.app/Contents/MacOS/state_management_comparison
```

Keep the window visible while it runs. macOS stops sending frames to hidden
windows. The output reports `frameTimeouts`, and any non-zero value means that
run's widget numbers are invalid.

## Scenarios

Every library implements the same interface ([`lib/harness.dart`](lib/harness.dart)),
one file per library in [`lib/libs/`](lib/libs/), written the way each
library's documentation recommends.

| Key | What is measured |
| --- | --- |
| `notifyMs` | 1,000,000 writes of distinct values to one state object with one listener, until the listener has seen all of them (`ever` / `stream.listen` / `container.listen` / `reaction`). |
| `createMs`, `disposeMs` | Create 100,000 state objects with one listener each; then remove the listeners and dispose them. |
| `heapBytesPerState` | Heap growth per state object with one listener, measured after a forced GC (profile build). |
| `diLookupMs` | 1,000,000 lookups of a registered singleton: `Get.find` / `container.read`. Bloc and MobX have no context-free container, so they show n/a. |
| `widgetsShared` | 1,000 widgets observing one value; 60 updates. Median and p90 of real frame build time (`FrameTiming.buildDuration`). |
| `widgetsOneOfMany` | 1,000 widgets each observing its own value; 60 updates to one value at a time. |
| `staleRebuilds` | One widget reads `sources[selector]`. It is pointed at each of 100 sources in turn, then every source it no longer reads is written once. Counts the rebuilds those writes cause; the correct answer is 0. |

Timings: 7 rounds per process, libraries visited in a rotated order each round,
median per library. The published file is the median of 3 process runs;
widget-frame figures use only runs with zero frame timeouts.

## Caveats

- One machine (Apple M4, macOS). Absolute numbers differ on phones; ratios are
  more portable, but not guaranteed.
- Microbenchmarks isolate one operation. In an app, frame build time is usually
  dominated by your widgets, and the `widgets*` scenarios show all five
  libraries within about a millisecond of each other.
- Each library is used through its public API, idiomatically. Better-tuned code
  for any of them is welcome as a pull request.
