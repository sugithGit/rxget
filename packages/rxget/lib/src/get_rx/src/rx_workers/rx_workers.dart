import 'dart:async';

import '../../../get_core/get_core.dart';
import '../../../get_state_manager/src/rx_flutter/rx_notifier.dart';
import '../rx_types/rx_types.dart';
import 'utils/debouncer.dart';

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
/// Workers attach straight to the variable's listener list: no stream, no
/// per-event allocation, no microtask hop. [onChange] runs synchronously,
/// right after the write that changed the value.
///
/// Error and done events only exist on the stream, so when [onError] or
/// [onDone] is given the worker listens to the stream instead (the previous
/// behaviour, delivered asynchronously).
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
  final remove = listener.addListener(
    () => onChange(listener.untrackedValue),
  );
  return () async => remove();
}

///
/// Called every time [listener] changes. As long as the [condition]
/// returns true.
///
/// [callback] runs synchronously after each change (or on the stream, i.e.
/// asynchronously, when [onError]/[onDone] is passed).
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

/// Ignore all changes in [listener] during [time] (1 sec by default) or until
/// [condition] is met (can be a [bool] expression or a `bool Function()`).
/// It brings the 1st "value" since the period of time, so
/// if you click a counter button 3 times in 1 sec, it will show you "1"
/// (after 1 sec of the first press)
/// click counter 3 times in 1 sec, it will show you "4" (after 1 sec)
/// click counter 2 times in 1 sec, it will show you "7" (after 1 sec).
///
/// Disposing the worker cancels a pending call.
///
/// ```dart
/// worker = interval(
///   state._count,
///   (value) => print(value),
///   time: const Duration(seconds: 1),
///   condition: () => state.count < 20,
/// );
/// ```
Worker interval<T>(
  GetListenable<T> listener,
  WorkerCallback<T> callback, {
  Duration time = const Duration(seconds: 1),
  Object? condition = true,
  Function? onError,
  void Function()? onDone,
  bool? cancelOnError,
}) {
  Timer? pending;
  final cancel = _subscribe<T>(
    listener,
    (value) {
      if ((pending?.isActive ?? false) || !_conditional(condition)) {
        return;
      }
      pending = Timer(time, () => callback(value));
    },
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  return Worker(() {
    pending?.cancel();
    return cancel();
  }, '[interval]');
}

/// [debounce] is similar to [interval], but sends the last value.
/// Useful for Anti DDos, every time the user stops typing for 1 second,
/// for instance.
/// When [listener] emits the last "value", when [time] hits,
/// it calls [callback] with the last "value" emitted.
///
/// Disposing the worker cancels a pending call.
///
/// ```dart
/// worker = debounce(
///   state._query,
///   search,
///   time: const Duration(milliseconds: 400),
/// );
/// ```
Worker debounce<T>(
  GetListenable<T> listener,
  WorkerCallback<T> callback, {
  Duration? time,
  Function? onError,
  void Function()? onDone,
  bool? cancelOnError,
}) {
  final debouncer = Debouncer(
    delay: time ?? const Duration(milliseconds: 800),
  );
  final cancel = _subscribe<T>(
    listener,
    (value) => debouncer(() => callback(value)),
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  return Worker(() {
    debouncer.cancel();
    return cancel();
  }, '[debounce]');
}

/// Handle to a running worker; [dispose] (or calling it) stops it.
///
/// Stores a cancellation callback: Future<void> Function() worker
/// Tracks type: String type (e.g., '[debounce]', '[interval]', '[ever]')
/// Supports disposal via dispose(); marks as disposed and calls worker
/// Allows being invoked as a function: call() delegates to dispose()
///
class Worker {
  Worker(this.worker, this.type);

  /// subscription.cancel() callback
  final Future<void> Function() worker;

  /// type of worker (debounce, interval, ever)..
  final String type;
  bool _disposed = false;

  bool get disposed => _disposed;

  void _log(String msg) {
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
