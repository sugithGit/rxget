import 'dart:async';

import 'package:flutter/widgets.dart';

/// Counts leaf-widget builds, so a scenario can report how many widgets a
/// single update rebuilt (fine-grained vs coarse rebuilds).
int leafBuilds = 0;

/// A leaf every library renders: a fixed-size cell showing one number.
Widget leaf(int value) {
  leafBuilds++;
  return SizedBox(
    width: 24,
    height: 12,
    child: Text('$value', style: const TextStyle(fontSize: 8)),
  );
}

/// Lays out [children] identically for every library.
Widget grid(List<Widget> children) => Directionality(
  textDirection: TextDirection.ltr,
  child: ColoredBox(
    color: const Color(0xFFFFFFFF),
    child: Wrap(children: children),
  ),
);

/// One widget-tree scenario for one library.
abstract class WidgetScenario {
  Widget build();

  /// Applies update number [i] (always a new value, so no library can skip it
  /// as "unchanged").
  void update(int i);

  Future<void> dispose();
}

/// The operations every library implements. A `null` member means the
/// library has no equivalent (reported as n/a, never as zero).
abstract class LibBench {
  String get name;

  /// Writes [n] distinct values to one state object with one listener, and
  /// completes once the listener has seen all [n] notifications.
  Future<void> notify(int n);

  /// Creates [n] state objects, each with one listener attached. Returns the
  /// handles so they stay alive until [disposeAll].
  Future<Object> createAll(int n);

  /// Removes the listeners and disposes the objects from [createAll].
  Future<void> disposeAll(Object handles);

  /// Resolves a registered singleton [n] times. `null` if the library has no
  /// context-free container.
  int Function(int n)? get diLookup;

  /// [widgets] widgets all observing one value.
  WidgetScenario shared(int widgets);

  /// [widgets] widgets, each observing its own value.
  WidgetScenario many(int widgets);

  /// One widget that reads `sources[selector]`, for measuring whether a
  /// widget keeps listening to values it no longer reads.
  DynamicScenario dynamicDeps(int sources);
}

/// One widget whose dependency changes: it shows `sources[selector]`.
abstract class DynamicScenario {
  Widget build();

  /// Points the widget at source [k].
  void select(int k);

  /// Writes a new value to source [j].
  void poke(int j);

  Future<void> dispose();
}

/// Yields to the event loop until [done] is true (for libraries that deliver
/// notifications asynchronously). Fails loudly instead of hanging.
Future<void> until(bool Function() done) async {
  final sw = Stopwatch()..start();
  while (!done()) {
    if (sw.elapsed > const Duration(seconds: 60)) {
      throw StateError('benchmark did not converge');
    }
    await Future<void>.delayed(Duration.zero);
  }
}
