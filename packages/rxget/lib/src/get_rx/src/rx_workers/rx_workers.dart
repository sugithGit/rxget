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

///
/// Called every time [listener] changes. As long as the [condition]
/// returns true.
///
/// [callback] runs in a microtask after each change, with the value that
/// change wrote. [condition] (a `bool` or a `bool Function()`) is evaluated
/// at that moment.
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
  if (onError != null || onDone != null) {
    return _streamWorker<T>(
      listener,
      (value) {
        if (_conditional(condition)) {
          callback(value);
        }
      },
      '[ever]',
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
  return _ListenerWorker<T>(listener, callback, condition, '[ever]');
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
  final useStream = onError != null || onDone != null;
  final parts = <Worker>[
    for (final rx in listeners)
      if (!useStream && rx is GetListenable)
        _ListenerWorker<Object?>(
          rx as GetListenable<Object?>,
          callback,
          condition,
          '[everAll]',
        )
      else
        _streamWorker<Object?>(
          rx,
          (value) {
            if (_conditional(condition)) {
              callback(value);
            }
          },
          '[everAll]',
          onError: onError,
          onDone: onDone,
          cancelOnError: cancelOnError,
        ),
  ];

  Future<void> cancel() async {
    for (final part in parts) {
      part
        .._disposed = true
        .._cancel();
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
  if (onError != null || onDone != null) {
    late final Worker ref;
    return ref = _streamWorker<T>(
      listener,
      (value) {
        if (ref._disposed || !_conditional(condition)) {
          return;
        }
        ref.dispose();
        callback(value);
      },
      '[once]',
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
  return _ListenerWorker<T>(
    listener,
    callback,
    condition,
    '[once]',
    once: true,
  );
}

/// A worker on the variable's stream. Only used when `onError`/`onDone` is
/// given, since error and done events only exist on the stream.
Worker _streamWorker<T>(
  RxInterface<T> listener,
  void Function(T value) onData,
  String type, {
  Function? onError,
  void Function()? onDone,
  bool? cancelOnError,
}) {
  final sub = listener.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  return Worker(sub.cancel, type);
}

/// Shared no-op for workers that cancel themselves in [Worker._cancel].
Future<void> _noCancel() async {}

/// A worker attached directly to a variable's listener list.
///
/// One object per worker, registered through a single method tear-off: no
/// stream, no `StreamController`, no per-event objects, and no chain of
/// closures. Delivery matches 1.0.0 (when workers went through a stream):
///
/// * the value is captured at the write, and delivered in a microtask after
///   it, in write order (several writes in one turn share one microtask);
/// * the `condition` is evaluated at delivery;
/// * the callback runs in the zone the worker was created in, and an error it
///   throws goes to that zone without stopping later deliveries;
/// * values still queued when the worker is disposed are dropped.
class _ListenerWorker<T> extends Worker {
  _ListenerWorker(
    this._source,
    this._callback,
    this._condition,
    String type, {
    bool once = false,
  }) : _zone = Zone.current,
       _once = once,
       _always = _condition == null || identical(_condition, true),
       super(_noCancel, type) {
    _source.addListener(_onNotify);
  }

  final GetListenable<T> _source;
  final WorkerCallback<T> _callback;
  final Object? _condition;
  final Zone _zone;
  final bool _once;

  /// The condition is the default `true` (or `null`): skip evaluating it.
  final bool _always;

  /// Values written since the last delivery, or `null` when none are queued.
  List<T>? _queued;

  void _onNotify() {
    final value = _source.untrackedValue;
    final queued = _queued;
    if (queued == null) {
      _queued = <T>[value];
      // Scheduled in the worker's zone, so the whole batch runs there with
      // one zone switch instead of one per value.
      _zone.scheduleMicrotask(_flush);
    } else {
      queued.add(value);
    }
  }

  void _flush() {
    final batch = _queued;
    _queued = null;
    if (batch == null) {
      return;
    }
    final callback = _callback;
    final length = batch.length;
    var i = 0;
    // One `try` around the loop rather than one per value. If a callback
    // throws, the error goes to the worker's zone (as with a stream
    // subscription) and delivery resumes with the next value.
    while (i < length) {
      try {
        if (_always && !_once) {
          // The common `ever` without a condition.
          for (; i < length; i++) {
            if (_disposed) {
              return;
            }
            callback(batch[i]);
          }
          return;
        }
        for (; i < length; i++) {
          if (_disposed) {
            return;
          }
          if (!_always && !_conditional(_condition)) {
            continue;
          }
          if (_once) {
            dispose();
          }
          callback(batch[i]);
        }
        return;
      } on Object catch (error, stack) {
        i++; // skip the value whose callback threw
        _zone.handleUncaughtError(error, stack);
      }
    }
  }

  @override
  void _cancel() {
    _queued = null;
    if (!_source.isDisposed) {
      _source.removeListener(_onNotify);
    }
  }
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
    Get.log('Worker $type $msg');
  }

  /// Stops whatever this worker is subscribed to.
  void _cancel() {
    worker();
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _cancel();
    _log('disposed');
  }

  void call() => dispose();
}
