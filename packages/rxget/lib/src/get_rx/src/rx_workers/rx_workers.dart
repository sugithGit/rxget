import 'dart:async';

import '../../../get_core/get_core.dart';
import '../../../get_state_manager/src/rx_flutter/rx_notifier.dart';
import '../rx_types/rx_types.dart';

bool _conditional(Object? condition) {
  if (condition == null) {
    return true;
  }
  if (condition is bool) {
    return condition;
  }
  if (condition is bool Function()) {
    return condition();
  }
  return true;
}

typedef WorkerCallback<T> = Function(T callback);

/// Manages disposal of a list of active Worker instances.
///
/// Holds List<Worker> and disposes all non-disposed ones.
/// Uses each Worker's dispose() to cancel subscriptions.
///
class Workers {
  Workers(this.workers);
  final List<Worker> workers;

  void dispose() {
    for (final worker in workers) {
      if (!worker._disposed) {
        worker.dispose();
      }
    }
  }
}

/// Subscribes [onChange] to [listener] and returns the function that
/// unsubscribes it.
///
/// Workers attach straight to the variable's listener list instead of going
/// through a broadcast stream (no `StreamController`, no event objects).
///
/// Delivery timing is the same as in 1.0.0: the value is captured at the
/// write, and [onChange] runs in a microtask right after it, in write order.
/// That keeps `condition` closures and code that awaits after a write
/// behaving exactly as before. Changes still queued when the worker is
/// disposed are dropped, as a cancelled stream subscription drops them.
///
/// Error and done events only exist on the stream, so when [onError] or
/// [onDone] is given the worker listens to the stream instead.
Future<void> Function() _subscribe<T>(
  GetListenable<T> listener,
  void Function(T value) onChange, {
  Function? onError,
  void Function()? onDone,
  bool? cancelOnError,
}) {
  if (onError != null || onDone != null) {
    return listener
        .listen(
          onChange,
          onError: onError,
          onDone: onDone,
          cancelOnError: cancelOnError,
        )
        .cancel;
  }
  // Like a stream subscription: runs in the zone it was created in, and an
  // error thrown by the callback goes to that zone instead of stopping
  // delivery.
  final deliver = Zone.current.bindUnaryCallbackGuarded<T>(onChange);
  var cancelled = false;
  List<T>? queued;

  void flush() {
    final batch = queued!;
    queued = null;
    for (final value in batch) {
      if (cancelled) {
        return;
      }
      deliver(value);
    }
  }

  final remove = listener.addListener(() {
    final value = listener.untrackedValue;
    final pending = queued;
    if (pending == null) {
      queued = <T>[value];
      scheduleMicrotask(flush);
    } else {
      pending.add(value);
    }
  });
  return () async {
    cancelled = true;
    remove();
  };
}

///
/// Called every time [listener] changes. As long as the [condition]
/// returns true.
///
/// [callback] runs in a microtask after each change, with the value that
/// change wrote.
///
/// ```dart
/// class _CountController extends GetxController<_CountState> {
///   late final Worker worker;
///
///   @override
///   void onInit() {
///     super.onInit();
///     worker = ever(state._count, (value) {
///       print('counter changed to: $value');
///       if (value == 10) worker.dispose();
///     }, condition: () => state.count > 5);
///   }
/// }
/// ```
Worker ever<T>(
  GetListenable<T> listener,
  WorkerCallback<T> callback, {
  Object? condition = true,
  Function? onError,
  void Function()? onDone,
  bool? cancelOnError,
}) {
  final cancel = _subscribe<T>(
    listener,
    (value) {
      if (_conditional(condition)) {
        callback(value);
      }
    },
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  return Worker(cancel, '[ever]');
}

/// Similar to [ever], but takes a list of [listeners], the condition
/// for the [callback] is common to all [listeners],
/// and the [callback] is executed to each one of them. The [Worker] is
/// common to all, so `worker.dispose()` will cancel all of them.
Worker everAll(
  List<RxInterface> listeners,
  WorkerCallback callback, {
  Object? condition = true,
  Function? onError,
  void Function()? onDone,
  bool? cancelOnError,
}) {
  void onChange(Object? value) {
    if (_conditional(condition)) {
      callback(value);
    }
  }

  final cancels = <Future<void> Function()>[
    for (final rx in listeners)
      if (rx is GetListenable)
        _subscribe<Object?>(
          rx as GetListenable<Object?>,
          onChange,
          onError: onError,
          onDone: onDone,
          cancelOnError: cancelOnError,
        )
      else
        rx
            .listen(
              onChange,
              onError: onError,
              onDone: onDone,
              cancelOnError: cancelOnError,
            )
            .cancel,
  ];

  Future<void> cancel() async {
    for (final c in cancels) {
      await c();
    }
  }

  return Worker(cancel, '[everAll]');
}

/// `once()` will execute only 1 time when [condition] is met and cancel
/// the subscription to the [listener] right after that.
/// [condition] defines when [callback] is called, and
/// can be a [bool] or a `bool Function()`.
///
/// ```dart
/// worker = once(state._count, (value) {
///   print('counter reached $value');
/// }, condition: () => state.count > 2);
/// ```
Worker once<T>(
  GetListenable<T> listener,
  WorkerCallback<T> callback, {
  Object? condition = true,
  Function? onError,
  void Function()? onDone,
  bool? cancelOnError,
}) {
  late final Worker ref;
  return ref = Worker(
    _subscribe<T>(
      listener,
      (value) {
        if (ref._disposed || !_conditional(condition)) {
          return;
        }
        ref.dispose();
        callback(value);
      },
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    ),
    '[once]',
  );
}

/// Handle to a running worker ([ever], [everAll], [once]).
///
/// [dispose] (or calling the worker) stops it; disposing twice is a no-op.
///
/// Need debounce/throttle behaviour? Build it on [ever] with a `Timer`, and
/// cancel that timer where you dispose the worker.
class Worker {
  Worker(this.worker, this.type);

  /// subscription.cancel() callback
  final Future<void> Function() worker;

  /// type of worker (`[ever]`, `[everAll]`, `[once]`).
  final String type;
  bool _disposed = false;

  bool get disposed => _disposed;

  void _log(String msg) {
    if (!Get.isLogEnable) {
      return;
    }
    // Subclasses log under their own name.
    // ignore: no_runtimetype_tostring
    Get.log('$runtimeType $type $msg');
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    worker();
    _log('disposed');
  }

  void call() => dispose();
}
