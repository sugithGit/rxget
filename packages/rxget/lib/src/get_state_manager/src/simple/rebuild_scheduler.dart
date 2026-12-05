import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Requests a rebuild of a reactive element (`Obx`, `Obl`, `GetBuilder`)
/// after one of its sources notified.
///
/// Outside a frame's build/layout/paint phase this is `markNeedsBuild()`
/// straight away, exactly like `setState`: no microtask, no allocation, and
/// any number of notifications before the next frame still cause one rebuild.
///
/// During that phase (an `update()` or an Rx write made while some widget is
/// building) marking an unrelated element dirty asserts, so the request is
/// deferred to a microtask, which runs once the frame has finished. Both
/// `Obx` and `GetBuilder` go through here, so they behave the same.
mixin ReactiveRebuildScheduler on Element {
  bool _rebuildDeferred = false;

  /// Asks for a rebuild following the rules above. [stillWanted] is checked
  /// again before a deferred rebuild runs (for example: not unmounted).
  void requestReactiveRebuild([bool Function()? stillWanted]) {
    if (!mounted) {
      return;
    }
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      markNeedsBuild();
      return;
    }
    if (_rebuildDeferred) {
      return;
    }
    _rebuildDeferred = true;
    scheduleMicrotask(() {
      _rebuildDeferred = false;
      if (mounted && (stillWanted?.call() ?? true)) {
        markNeedsBuild();
      }
    });
  }
}
