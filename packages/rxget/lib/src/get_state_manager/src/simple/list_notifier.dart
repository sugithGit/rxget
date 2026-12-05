import 'dart:collection';

import 'package:flutter/foundation.dart';

/// A callback that removes a listener. Returned by [ListNotifierSingleMixin.addListener].
typedef Disposer = void Function();

/// A callback used to trigger a state update on a widget.
typedef GetStateUpdate = void Function();

/// Debug-only settings that control how much detail reactive objects keep
/// about their own lifecycle.
///
/// A reactive variable is almost never used in the same place it was declared
/// or closed:
///
/// ```dart
/// class CounterState extends GetxState {
///   final a = 8.obs; // <- declared here
///
///   @override
///   void onClose() {
///     a.close(); // <- closed here
///   }
///
///   void bump() => a.value++; // <- blows up here
/// }
/// ```
///
/// Knowing only the last line is rarely enough to fix the bug, so every
/// reactive object records the stack trace of where it was created and of
/// where it was closed, and the "used after close" error prints both.
///
/// These stack traces are captured only when assertions are enabled (debug
/// builds). Capturing them costs a little time and memory, so it can be turned
/// off for, say, a debug-mode benchmark:
///
/// ```dart
/// void main() {
///   RxLifecycleDebug.captureStackTraces = false;
///   runApp(const MyApp());
/// }
/// ```
abstract final class RxLifecycleDebug {
  /// Whether reactive objects record where they were created and closed.
  ///
  /// Defaults to `true`. Only consulted when assertions are enabled; profile
  /// and release builds never capture these stack traces.
  static bool captureStackTraces = true;

  /// How many frames of the creation/disposal stack traces are printed in the
  /// "used after close" error.
  static int stackFrameCount = 8;
}

/// Captures the current stack trace, but only in debug mode and only while
/// [RxLifecycleDebug.captureStackTraces] is on. Returns `null` otherwise.
StackTrace? debugCaptureLifecycleStack() {
  StackTrace? stack;
  assert(() {
    if (RxLifecycleDebug.captureStackTraces) {
      stack = StackTrace.current;
    }
    return true;
  }(), 'debugCaptureLifecycleStack');
  return stack;
}

/// Builds the error thrown when a reactive object is touched after it has been
/// closed.
///
/// [type] is the runtime type of the object, [label] its optional
/// [ListNotifierSingleMixin.debugLabel], and [member] the member that was used
/// (`'value'`, `'listen'`, `'close'`...). [creationStack] and [disposeStack]
/// are the traces captured by [debugCaptureLifecycleStack], and are what turns
/// a vague failure into a pair of clickable source locations.
FlutterError debugRxUseAfterCloseError({
  required String type,
  required String member,
  String? label,
  StackTrace? creationStack,
  StackTrace? disposeStack,
}) {
  final named = label == null ? 'A $type' : 'The $type "$label"';
  final closedTwice = member == 'close' || member == 'dispose';
  final observed = member == 'addListener' || member == 'refresh';
  final createdAt = _debugCallSite(creationStack);
  final closedAt = _debugCallSite(disposeStack);

  return FlutterError.fromParts(<DiagnosticsNode>[
    ErrorSummary(
      closedTwice
          ? '$named was closed twice.'
          : '$named was used after being closed.',
    ),
    ErrorDescription(
      closedTwice
          ? 'close() was called on a $type that had already been closed, so '
                'there is nothing left to release.'
          : observed
          ? 'An Obx/GetX widget (or another listener) tried to observe this '
                '$type after close() was called on it. A closed reactive '
                'variable can no longer be observed, written to or listened to.'
          : '$type.$member was called after close(). A closed reactive '
                'variable can no longer be observed, written to or listened to.',
    ),
    if (createdAt != null)
      ErrorDescription('\nThe $type was declared at:\n  $createdAt')
    else if (creationStack == null)
      ErrorHint(
        '\nWhere this $type was declared was not recorded. Run in debug mode '
        'with RxLifecycleDebug.captureStackTraces set to true to find out '
        'which variable this is.',
      ),
    if (closedAt != null) ErrorDescription('and closed at:\n  $closedAt'),
    if (creationStack != null)
      _debugStackNode('Where the $type was declared', creationStack),
    if (disposeStack != null)
      _debugStackNode('Where the $type was closed', disposeStack),
    if (closedTwice)
      ErrorHint(
        'Close each reactive variable exactly once, usually in the onClose() '
        'of the state or controller that owns it. If the same variable can be '
        'closed from more than one place, guard it with `if (!isDisposed)`.',
      )
    else ...<DiagnosticsNode>[
      ErrorHint(
        'Either the variable is being closed too early, or it is still in use '
        'after its owner was disposed. The two locations above tell you which '
        'variable this is and when it went away.',
      ),
      ErrorHint(
        'Reactive variables created in a GetxState are meant to be closed in '
        "that state's onClose(); closing them by hand elsewhere usually means "
        'they are closed while something is still observing them.',
      ),
    ],
  ]);
}

/// Whether [frame] belongs to rxget, Flutter or the Dart SDK rather than to
/// the code the developer wrote.
bool _isFrameworkFrame(String frame) =>
    frame.contains('package:rxget/') ||
    frame.contains('package:flutter/') ||
    frame.contains('(dart:');

/// The frames of [stack] with the leading rxget/Flutter/SDK frames removed, so
/// the trace starts at the application code that reached into rxget.
List<String> _debugAppFrames(StackTrace stack) {
  final frames = stack
      .toString()
      .trimRight()
      .split('\n')
      .where((frame) => frame.trim().isNotEmpty)
      .toList();
  final firstAppFrame = frames.indexWhere(
    (frame) => !_isFrameworkFrame(frame),
  );
  return firstAppFrame <= 0 ? frames : frames.sublist(firstAppFrame);
}

/// Returns the single line of [stack] that a developer wants to jump to: the
/// first frame of their own code, without its `#3` frame number.
String? _debugCallSite(StackTrace? stack) {
  if (stack == null) {
    return null;
  }
  final frames = _debugAppFrames(stack);
  if (frames.isEmpty) {
    return null;
  }
  return frames.first.trim().replaceFirst(RegExp(r'^#\d+\s+'), '');
}

/// Wraps [stack] in a diagnostics node, dropping the rxget frames and
/// truncating to [RxLifecycleDebug.stackFrameCount] frames so the error stays
/// readable.
DiagnosticsNode _debugStackNode(String name, StackTrace stack) {
  final frames = _debugAppFrames(stack);
  final hidden = frames.length - RxLifecycleDebug.stackFrameCount;
  final shown = hidden > 0
      ? <String>[
          ...frames.take(RxLifecycleDebug.stackFrameCount),
          '...     ($hidden more frames)',
        ]
      : frames;
  return DiagnosticsStackTrace(name, StackTrace.fromString(shown.join('\n')));
}

/// A [Listenable] that supports both single listeners and grouped listeners by ID.
///
/// Combines [ListNotifierSingleMixin] and [ListNotifierGroupMixin].
class ListNotifier extends Listenable
    with ListNotifierSingleMixin, ListNotifierGroupMixin {}

/// A Notifier with single listeners only.
///
/// This is the base of every reactive variable, so it deliberately does not
/// carry the grouped-listener machinery of [ListNotifier] (which only
/// `GetxController.update([ids])` needs).
class ListNotifierSingle = Listenable with ListNotifierSingleMixin;

/// Debug-only details of a notifier, allocated only when one is needed (a
/// [ListNotifierSingleMixin.debugLabel] is set, or a stack trace is captured
/// in debug mode). Keeps every reactive object one field smaller in release.
class _NotifierDebugInfo {
  _NotifierDebugInfo(this.creationStack);
  String? label;
  final StackTrace? creationStack;
  StackTrace? disposeStack;
}

/// Marks a disposed notifier in [ListNotifierSingleMixin._rest].
const List<GetStateUpdate> _disposedMarker = <GetStateUpdate>[];

/// This mixin add to Listenable the addListener, removerListener and
/// containsListener implementation
mixin ListNotifierSingleMixin on Listenable {
  // Listener storage, in registration order. The first listener lives in
  // [_first] and only the second and later ones in [_rest], so the common
  // cases — no listener, or exactly one — need no list at all: less memory
  // per reactive object and a direct call on every write. [_rest] is
  // [_disposedMarker] once disposed, so `isDisposed` is one identity check.
  GetStateUpdate? _first;
  List<GetStateUpdate>? _rest;

  _NotifierDebugInfo? _debug = _debugInfoAtCreation();

  static _NotifierDebugInfo? _debugInfoAtCreation() {
    final stack = debugCaptureLifecycleStack();
    return stack == null ? null : _NotifierDebugInfo(stack);
  }

  /// An optional name for this object, used in debug messages.
  ///
  /// A stack trace can only point at the line a variable was declared on; a
  /// label can name it. Useful when several reactive variables are declared on
  /// the same line or built inside a loop:
  ///
  /// ```dart
  /// final a = 8.obs..debugLabel = 'CounterState.a';
  /// ```
  String? get debugLabel => _debug?.label;
  set debugLabel(String? value) {
    (_debug ??= _NotifierDebugInfo(null)).label = value;
  }

  StackTrace? get _debugCreationStack => _debug?.creationStack;

  /// Registers a [listener] and returns a [Disposer] to unregister it.
  @override
  Disposer addListener(GetStateUpdate listener) {
    assert(debugAssertNotDisposed('addListener'), 'ListNotifier was disposed');
    _add(listener);
    return () => _remove(listener);
  }

  void _add(GetStateUpdate listener) {
    if (_first == null && _rest == null) {
      _first = listener;
    } else {
      (_rest ??= <GetStateUpdate>[]).add(listener);
    }
  }

  /// Removes one registration of [listener]. Safe after dispose.
  void _remove(GetStateUpdate listener) {
    final rest = _rest;
    if (identical(rest, _disposedMarker)) {
      return;
    }
    if (_first == listener) {
      // Keep registration order: the next listener becomes the first.
      if (rest == null || rest.isEmpty) {
        _first = null;
      } else {
        _first = rest.removeAt(0);
      }
      if (rest != null && rest.isEmpty) {
        _rest = null;
      }
      return;
    }
    if (rest != null) {
      rest.remove(listener);
      if (rest.isEmpty) {
        _rest = null;
      }
    }
  }

  /// Returns `true` if [listener] is currently registered.
  bool containsListener(GetStateUpdate listener) {
    final rest = _rest;
    if (identical(rest, _disposedMarker)) {
      return false;
    }
    return _first == listener || (rest != null && rest.contains(listener));
  }

  @override
  void removeListener(VoidCallback listener) {
    assert(
      debugAssertNotDisposed('removeListener'),
      'ListNotifier was disposed',
    );
    _remove(listener);
  }

  /// Notifies all registered listeners to trigger a rebuild.
  @protected
  void refresh() {
    assert(debugAssertNotDisposed('refresh'), 'ListNotifier was disposed');
    _notifyUpdate();
  }

  /// Notifies all listeners without the debug use-after-close check. For
  /// subclasses whose write path has already checked [isDisposed].
  @protected
  @pragma('vm:prefer-inline')
  void notifyListenersUnchecked() => _notifyUpdate();

  /// Reports a read access to the [Notifier] system so reactive widgets can track dependencies.
  @protected
  void reportRead() {
    Notifier.instance.read(this);
  }

  /// Reports a disposer callback to the [Notifier] system for cleanup.
  @protected
  void reportAdd(VoidCallback disposer) {
    Notifier.instance.add(disposer);
  }

  @pragma('vm:prefer-inline')
  void _notifyUpdate() {
    final rest = _rest;
    if (rest == null) {
      // No listener, or exactly one: the case on almost every write.
      _first?.call();
      return;
    }
    if (identical(rest, _disposedMarker)) {
      return;
    }
    // Several listeners. Walk a snapshot, so a listener that adds or removes
    // listeners does not disturb this notification.
    final first = _first;
    final snapshot = List<GetStateUpdate>.of(rest, growable: false);
    first?.call();
    for (final listener in snapshot) {
      listener();
    }
  }

  /// Whether this notifier has been disposed.
  bool get isDisposed => identical(_rest, _disposedMarker);

  /// Throws a detailed [FlutterError] when this object is used after being
  /// closed, naming the variable (when a [debugLabel] is set), the line it was
  /// declared on and the line that closed it.
  ///
  /// [member] is the member being used, so the message can say what was
  /// attempted. Always returns `true`, so it can be used inside an `assert`.
  @protected
  bool debugAssertNotDisposed([String member = 'value']) {
    assert(() {
      if (isDisposed) {
        throw debugRxUseAfterCloseError(
          type: '$runtimeType',
          member: member,
          label: debugLabel,
          creationStack: _debugCreationStack,
          disposeStack: _debug?.disposeStack,
        );
      }
      return true;
    }(), 'ListNotifier was disposed');
    return true;
  }

  /// The current number of registered listeners.
  int get listenersLength {
    assert(
      debugAssertNotDisposed('listenersLength'),
      'ListNotifier was disposed',
    );
    return (_first == null ? 0 : 1) + (_rest?.length ?? 0);
  }

  /// Disposes all listeners and marks the notifier as disposed.
  @mustCallSuper
  void dispose() {
    assert(debugAssertNotDisposed('close'), 'ListNotifier was disposed');
    final stack = debugCaptureLifecycleStack();
    if (stack != null) {
      (_debug ??= _NotifierDebugInfo(null)).disposeStack = stack;
    }
    _first = null;
    _rest = _disposedMarker;
  }
}

/// A mixin that adds grouped listener support identified by [Object] keys.
///
/// Each group maintains its own [ListNotifierSingleMixin] so listeners
/// can be notified independently. Its [dispose] also disposes the single
/// listeners, so a [ListNotifier] is fully released by one call.
mixin ListNotifierGroupMixin on ListNotifierSingleMixin {
  /// Allocated on first use. Most controllers only ever call `update()` with
  /// no ids, and every [ListNotifier] mixes this in, so an eagerly created
  /// [HashMap] is a per-controller allocation that usually stays empty.
  HashMap<Object?, ListNotifierSingleMixin>? _updatersGroupIds;

  /// Whether [dispose] has run. Tracked separately from [_updatersGroupIds]
  /// now that a null map only means "no group has been used yet".
  bool _groupDisposed = false;

  /// Where [dispose] was called. Captured in debug mode only.
  StackTrace? _debugGroupDisposeStack;

  /// The group map, creating it on first use.
  HashMap<Object?, ListNotifierSingleMixin> get _groupIds =>
      _updatersGroupIds ??= HashMap<Object?, ListNotifierSingleMixin>();

  void _notifyGroupUpdate(Object id) {
    _updatersGroupIds?[id]?._notifyUpdate();
  }

  /// Reports a read to the [Notifier] system for the group identified by [id].
  @protected
  void notifyGroupChildrens(Object id) {
    assert(
      _debugAssertGroupNotDisposed('notifyGroupChildrens'),
      'ListNotifier was disposed',
    );
    Notifier.instance.read(
      _groupIds.putIfAbsent(id, ListNotifierSingle.new),
    );
  }

  /// Returns `true` if a listener group with the given [id] exists.
  bool containsId(Object id) {
    return _updatersGroupIds?.containsKey(id) ?? false;
  }

  /// Notifies all listeners in the group identified by [id].
  @protected
  void refreshGroup(Object id) {
    assert(
      _debugAssertGroupNotDisposed('refreshGroup'),
      'ListNotifier was disposed',
    );
    _notifyGroupUpdate(id);
  }

  /// Same as [ListNotifierSingleMixin.debugAssertNotDisposed], for the grouped
  /// listeners held by this mixin.
  bool _debugAssertGroupNotDisposed([String member = 'value']) {
    assert(() {
      if (_groupDisposed) {
        throw debugRxUseAfterCloseError(
          type: '$runtimeType',
          member: member,
          label: debugLabel,
          creationStack: _debugCreationStack,
          disposeStack: _debugGroupDisposeStack,
        );
      }
      return true;
    }(), 'ListNotifier was disposed');
    return true;
  }

  /// Removes a [listener] from the group identified by [id].
  void removeListenerId(Object id, VoidCallback listener) {
    assert(
      _debugAssertGroupNotDisposed('removeListenerId'),
      'ListNotifier was disposed',
    );
    _updatersGroupIds?[id]?.removeListener(listener);
  }

  /// Disposes all listener groups, then the single listeners.
  @override
  @mustCallSuper
  void dispose() {
    assert(
      _debugAssertGroupNotDisposed('close'),
      'ListNotifier was disposed',
    );
    _debugGroupDisposeStack = debugCaptureLifecycleStack();
    _groupDisposed = true;
    _updatersGroupIds?.forEach((key, value) => value.dispose());
    _updatersGroupIds = null;
    super.dispose();
  }

  /// Adds a [listener] to the group identified by [key].
  ///
  /// Creates the group if it doesn't exist. Returns a [Disposer].
  Disposer addListenerId(Object? key, GetStateUpdate listener) {
    assert(
      _debugAssertGroupNotDisposed('addListenerId'),
      'ListNotifier was disposed',
    );
    return _groupIds
        .putIfAbsent(key, ListNotifierSingle.new)
        .addListener(
          listener,
        );
  }

  /// To dispose an [id] from future updates(), this ids are registered
  /// by `GetBuilder()` or similar, so is a way to unlink the state change with
  /// the Widget from the Controller.
  void disposeId(Object id) {
    _updatersGroupIds?.remove(id)?.dispose();
  }
}

/// The central notification hub for `GetX` and `Obx` reactivity.
///
/// Tracks which reactive variables are read during a widget build
/// and wires up the appropriate listeners for automatic rebuilds.
class Notifier {
  Notifier._();

  static Notifier? _instance;

  /// Returns the singleton [Notifier] instance.
  static Notifier get instance => _instance ??= Notifier._();

  NotifyData? _notifyData;

  /// Registers a dispose [listener] for cleanup when the observer unmounts.
  void add(VoidCallback listener) {
    _notifyData?.disposers.add(listener);
  }

  /// Subscribes the current observer to [updaters] changes.
  void read(ListNotifierSingleMixin updaters) {
    final data = _notifyData;
    if (data == null) {
      return;
    }
    // Recording the read first makes every repeat read of the same variable
    // within one pass a single hash lookup, instead of a linear scan of that
    // variable's listener list.
    if (!data.observed.add(updaters)) {
      return;
    }
    // Already subscribed during the previous pass: skip the linear scan of
    // the listener list. This is the common case for every rebuild after the
    // first, and the scan grows with the number of widgets observing the
    // same variable. A disposed notifier falls through so that observing it
    // still reports the use-after-close error.
    final previous = data.previous;
    if (previous != null &&
        previous.contains(updaters) &&
        !updaters.isDisposed) {
      return;
    }
    final listener = data.updater;
    if (!updaters.containsListener(listener)) {
      updaters.addListener(listener);
    }
  }

  /// Executes [builder] within a reactive scope tracked by [data].
  ///
  /// Any [GetListenable] read during [builder] execution will be
  /// automatically subscribed to [data.updater].
  T append<T>(NotifyData data, T Function() builder) {
    final previous = _notifyData;
    _notifyData = data;
    try {
      final result = builder();
      if (data.observed.isEmpty &&
          data.disposers.isEmpty &&
          data.throwException) {
        throw ObxError();
      }
      return result;
    } finally {
      // Restored rather than cleared, so a nested reactive scope hands the
      // outer one back intact, and a build that throws cannot leave reads from
      // unrelated widgets attaching themselves to a dead scope.
      _notifyData = previous;
    }
  }
}

/// Keeps one reactive widget subscribed to exactly the reactive objects its
/// most recent pass read.
///
/// A reactive scope re-registers its dependencies every time it runs. Without
/// a diff between passes, a widget that reads a different set of variables
/// each time — a list row rebound to another model, a branch behind a flag —
/// keeps the subscriptions it no longer needs, and with them a strong
/// reference to every reactive object it has ever touched. [run] drops the
/// ones the latest pass did not read.
class RxObserverScope {
  /// Creates a scope that calls [updater] when an observed object changes.
  RxObserverScope(this.updater);

  /// Called when any currently observed object notifies.
  final GetStateUpdate updater;

  /// Cleanups that are not observations, such as `bindStream` subscriptions.
  /// These live as long as the scope does.
  final List<VoidCallback> disposers = <VoidCallback>[];

  // Identity, not equality: an Rx delegates `hashCode` and `==` to its value,
  // so a normal Set would call `value` on insertion, which reports another
  // read and recurses. Tracking is about distinct objects anyway — two
  // variables that happen to hold equal values are still two dependencies.
  Set<ListNotifierSingleMixin> _observed =
      LinkedHashSet<ListNotifierSingleMixin>.identity();

  bool _closed = false;

  /// Whether [close] has run, meaning the widget owning this scope is gone.
  bool get isClosed => _closed;

  /// Runs [body] as a reactive pass, then rewires the subscriptions to match
  /// what it actually read.
  T run<T>(T Function() body, {bool throwException = true}) {
    if (_closed) {
      return body();
    }
    final previous = _observed;
    final current = LinkedHashSet<ListNotifierSingleMixin>.identity();
    _observed = current;
    try {
      return Notifier.instance.append(
        NotifyData(
          updater: updater,
          disposers: disposers,
          observed: current,
          previous: previous,
          throwException: throwException,
        ),
        body,
      );
    } finally {
      for (final notifier in previous) {
        if (!current.contains(notifier) && !notifier.isDisposed) {
          notifier.removeListener(updater);
        }
      }
    }
  }

  /// Unsubscribes from everything and runs the collected [disposers].
  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    for (final notifier in _observed) {
      // A reactive variable is often closed by its controller before the
      // widget observing it unmounts, and removing a listener from a closed
      // notifier trips its own dispose assertion.
      if (!notifier.isDisposed) {
        notifier.removeListener(updater);
      }
    }
    _observed = LinkedHashSet<ListNotifierSingleMixin>.identity();
    for (final disposer in disposers) {
      disposer();
    }
    disposers.clear();
  }
}

/// Data payload used by [Notifier] to track reactive subscriptions.
class NotifyData {
  /// Creates a [NotifyData].
  const NotifyData({
    required this.updater,
    required this.disposers,
    required this.observed,
    this.previous,
    this.throwException = true,
  });

  /// The callback that triggers a widget rebuild.
  final GetStateUpdate updater;

  /// Cleanup callbacks to run when the observer is unmounted.
  final List<VoidCallback> disposers;

  /// The reactive objects read during this pass, filled in by
  /// [Notifier.read]. [RxObserverScope] diffs it against the previous pass to
  /// release subscriptions that are no longer needed.
  final Set<ListNotifierSingleMixin> observed;

  /// What the previous pass of the same scope observed, and is therefore
  /// still subscribed to while this pass runs. Lets [Notifier.read] skip
  /// re-checking those subscriptions.
  final Set<ListNotifierSingleMixin>? previous;

  /// Whether to throw an [ObxError] if no reactive variables are tracked.
  final bool throwException;
}

/// An error thrown when an `Obx` or `GetX` widget fails to track any observable.
class ObxError extends Error {
  /// Creates an [ObxError].
  ObxError();
  @override
  String toString() {
    return """
      [Get] the improper use of a GetX has been detected. 
      You should only use GetX or Obx for the specific widget that will be updated.
      If you are seeing this error, you probably did not insert any observable variables into GetX/Obx 
      or insert them outside the scope that GetX considers suitable for an update 
      (example: GetX => HeavyWidget => variableObservable).
      If you need to update a parent widget and a child widget, wrap each one in an Obx/GetX.
      """;
  }
}
