import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../get_rx/src/rx_types/rx_types.dart';
import '../simple/list_notifier.dart';

/// A callback that takes no arguments and returns nothing.
typedef VoidCallback = void Function();

/// Stream-related state of a [GetListenable], allocated on first use. Most
/// reactive variables are only ever observed by widgets and workers, so they
/// never pay for these fields.
class _RxStreams<T> {
  // Closed by GetListenable.close().
  // ignore: close_sinks
  StreamController<T>? controller;

  /// Removes the notification → stream bridge while the stream has
  /// subscribers.
  Disposer? bridge;

  /// Subscriptions from `bindStream`, cancelled on close.
  List<StreamSubscription<Object?>>? bound;
}

class GetListenable<T> extends ListNotifierSingle implements RxInterface<T> {
  GetListenable(T initial) : _value = initial;

  T _value;

  _RxStreams<T>? _streams;

  /// The broadcast controller behind [stream] and [listen].
  ///
  /// The bridge from notifications to stream events is only attached while
  /// the stream has at least one subscriber, and is re-attached when a new
  /// subscriber arrives after all previous ones cancelled.
  StreamController<T> get subject {
    final streams = _streams ??= _RxStreams<T>();
    return streams.controller ??= StreamController<T>.broadcast(
      onListen: () {
        if (!isDisposed) {
          streams.bridge ??= addListener(_streamListener);
        }
      },
      onCancel: () {
        streams.bridge?.call();
        streams.bridge = null;
      },
    );
  }

  void _streamListener() {
    _streams?.controller?.add(_value);
  }

  /// Keeps [subscription] alive until [close], then cancels it.
  @protected
  void addBoundSubscription(StreamSubscription<Object?> subscription) {
    ((_streams ??= _RxStreams<T>()).bound ??= <StreamSubscription<Object?>>[])
        .add(subscription);
  }

  /// The current value without registering a read with an enclosing
  /// `Obx`/`Obl`, so reading it never subscribes the widget that is building.
  ///
  /// Use it in callbacks, workers and comparisons where you need the value but
  /// do not want to depend on it.
  T get untrackedValue => _value;

  /// Notifies every listener (`Obx`, `GetBuilder`, workers, streams) without
  /// changing the value.
  ///
  /// Use it after mutating the held object in place:
  ///
  /// ```dart
  /// todos[i].done = true;
  /// todos.refresh();
  /// ```
  ///
  /// Does nothing after [close], like writes to [value].
  @override
  void refresh() {
    if (!isDisposed) {
      notifyListenersUnchecked();
    }
  }

  /// Notifies listeners even if [newValue] equals the current value.
  /// Does nothing after [close].
  @protected
  void setValueAndNotify(T newValue) {
    if (isDisposed) {
      return;
    }
    _value = newValue;
    notifyListenersUnchecked();
  }

  @override
  @mustCallSuper
  void close() {
    final streams = _streams;
    if (streams != null) {
      _streams = null;
      final bound = streams.bound;
      if (bound != null) {
        for (final sub in bound) {
          sub.cancel();
        }
      }
      streams.bridge?.call();
      streams.controller?.close();
    }
    dispose();
  }

  Stream<T> get stream {
    return subject.stream;
  }

  @override
  T get value {
    reportRead();
    return _value;
  }

  /// Sets the value and notifies listeners, if it changed.
  ///
  /// Writes after [close] are ignored, so an async result that lands after
  /// its controller was disposed does not throw. The comparison uses the
  /// current value without registering a read, so writing to a variable
  /// inside an `Obx` never subscribes that `Obx` to it.
  set value(T newValue) {
    // The hot path: one identity check, one comparison, one direct call.
    if (isDisposed || _value == newValue) {
      return;
    }
    _value = newValue;
    notifyListenersUnchecked();
  }

  T? call([T? v]) {
    if (v != null) {
      value = v;
    }
    return value;
  }

  @override
  StreamSubscription<T> listen(
    void Function(T)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError ?? false,
  );

  @override
  String toString() => value.toString();
}
