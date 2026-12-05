import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../get_rx/src/rx_types/rx_types.dart';
import '../simple/list_notifier.dart';

/// A callback that takes no arguments and returns nothing.
typedef VoidCallback = void Function();

class GetListenable<T> extends ListNotifierSingle implements RxInterface<T> {
  GetListenable(T val) : _value = val;

  StreamController<T>? _controller;

  /// Removes [_streamListener] while the stream has subscribers.
  Disposer? _streamDisposer;

  /// The broadcast controller behind [stream], [listen] and the workers.
  ///
  /// The bridge from notifications to stream events is only attached while
  /// the stream has at least one subscriber, and is re-attached when a new
  /// subscriber arrives after all previous ones cancelled. (Attaching it once
  /// and detaching it on the first `onCancel` meant that after a worker was
  /// disposed, every later `listen`/`ever` on the same variable got nothing.)
  StreamController<T> get subject =>
      _controller ??= StreamController<T>.broadcast(
        onListen: () {
          if (!isDisposed) {
            _streamDisposer ??= addListener(_streamListener);
          }
        },
        onCancel: () {
          _streamDisposer?.call();
          _streamDisposer = null;
        },
      );

  void _streamListener() {
    _controller?.add(_value);
  }

  /// The current value without registering a read with an enclosing
  /// `Obx`/`Obl`. Use it inside setters and comparisons so writing to a
  /// variable never subscribes the widget that is building to it.
  @protected
  T get untrackedValue => _value;

  /// Notifies listeners even if [newValue] equals the current value.
  @protected
  void setValueAndNotify(T newValue) {
    _value = newValue;
    refresh();
  }

  @override
  @mustCallSuper
  void close() {
    _streamDisposer?.call();
    _streamDisposer = null;
    _controller?.close();
    dispose();
  }

  Stream<T> get stream {
    return subject.stream;
  }

  T _value;

  @override
  T get value {
    reportRead();
    return _value;
  }

  void _notify() {
    refresh();
  }

  set value(T newValue) {
    if (_value == newValue) {
      return;
    }
    _value = newValue;
    _notify();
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
