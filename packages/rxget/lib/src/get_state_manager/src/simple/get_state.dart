// ignore_for_file: overridden_fields
// ignore_for_file: avoid_multiple_declarations_per_line
// ignore_for_file: document_ignores

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../rxget.dart';
import 'list_notifier.dart';

/// A factory function that returns an instance of type [T].
typedef InitBuilder<T> = T Function();

/// A builder function that receives a [GetLifeCycleMixin] controller and returns a [Widget].
typedef GetControllerBuilder<T extends GetLifeCycleMixin> =
    Widget Function(T controller);

/// A widget that rebuilds when its associated [GetxController] updates.
///
/// This is a convenience widget that wraps a [Binder] and [Builder]
/// to observe controller changes and rebuild the [builder] callback.
class GetBuilder<T extends GetxController> extends StatelessWidget {
  /// Creates a [GetBuilder] widget.
  ///
  /// - [builder]: called with the controller instance to produce the widget tree.
  /// - [init]: optional initial controller instance.
  /// - [global]: whether to use the global Get instance registry.
  /// - [autoRemove]: whether to automatically remove the controller when disposed.
  /// - [assignId]: whether to assign an ID for this binding.
  /// - [filter]: an optional filter function that limits rebuilds.
  /// - [tag]: optional tag for the controller instance.
  /// - [id]: optional identifier to listen to specific update groups.
  const GetBuilder({
    required this.builder,
    super.key,
    this.init,
    this.global = true,
    this.autoRemove = true,
    this.assignId = false,
    this.initState,
    this.filter,
    this.tag,
    this.dispose,
    this.id,
    this.didChangeDependencies,
    this.didUpdateWidget,
  });

  /// Builder callback that receives the controller and returns a widget.
  final GetControllerBuilder<T> builder;

  /// Whether to use the global dependency registry.
  final bool global;

  /// Optional identifier to listen to specific update groups.
  final Object? id;

  /// Optional tag for the controller instance.
  final String? tag;

  /// Whether to automatically delete the controller when disposed.
  final bool autoRemove;

  /// Whether to assign a unique ID for this binding.
  final bool assignId;

  /// Optional filter to limit rebuilds to specific state changes.
  final Object Function(T value)? filter;

  /// Callback invoked when the element is first inserted into the tree.
  final void Function(BindElement<T> state)? initState;

  /// Callback invoked when the element is permanently removed from the tree.
  final void Function(BindElement<T> state)? dispose;

  /// Callback invoked when a dependency of this element changes.
  final void Function(BindElement<T> state)? didChangeDependencies;

  /// Callback invoked when the parent widget rebuilds with a new configuration.
  final void Function(Binder<T> oldWidget, BindElement<T> state)?
  didUpdateWidget;

  /// Optional initial controller instance.
  final T? init;

  @override
  Widget build(BuildContext context) {
    return Binder(
      init: init == null ? null : () => init!,
      global: global,
      autoRemove: autoRemove,
      assignId: assignId,
      initState: initState,
      filter: filter,
      tag: tag,
      dispose: dispose,
      id: id,
      lazy: false,
      didChangeDependencies: didChangeDependencies,
      didUpdateWidget: didUpdateWidget,
      child: Builder(
        builder: (context) {
          final controller = _controllerOf<T>(context, rebuild: true);
          return builder(controller);
        },
      ),
    );
  }
}

/// Retrieves the controller of type [T] from the nearest [Binder] ancestor.
///
/// If [rebuild] is `true`, the calling context subscribes to controller
/// updates, which is what makes a [GetBuilder] rebuild on `update()`.
T _controllerOf<T>(BuildContext context, {bool rebuild = false}) {
  // Only called from the Builder that GetBuilder places directly under its
  // own Binder<T>, so the ancestor always exists.
  final inheritedElement =
      context.getElementForInheritedWidgetOfExactType<Binder<T>>()!
          as BindElement<T>;

  if (rebuild) {
    context.dependOnInheritedElement(inheritedElement);
  }

  return inheritedElement.controller;
}

class Binder<T> extends InheritedWidget {
  /// Create an inherited widget that updates its dependents when [GetxController]
  /// sends notifications.
  ///
  /// The [child] argument is required
  const Binder({
    required super.child,
    super.key,
    this.init,
    this.global = true,
    this.autoRemove = true,
    this.assignId = false,
    this.lazy = true,
    this.initState,
    this.filter,
    this.tag,
    this.dispose,
    this.id,
    this.didChangeDependencies,
    this.didUpdateWidget,
    this.create,
  });

  /// Factory function that lazily creates the controller.
  final InitBuilder<T>? init;

  /// Context-aware factory to create the controller.
  final InstanceCreateBuilderCallback? create;

  /// Whether to register the instance globally.
  final bool global;

  /// Optional identifier to listen to specific update groups.
  final Object? id;

  /// Optional tag for the controller instance.
  final String? tag;

  /// Whether to lazily initialize the controller.
  final bool lazy;

  /// Whether to automatically remove the controller when disposed.
  final bool autoRemove;

  /// Whether to assign a unique ID for this binding.
  final bool assignId;

  /// Optional filter that limits rebuilds.
  final Object Function(T value)? filter;

  /// Callback invoked when the element is first inserted into the tree.
  final void Function(BindElement<T> state)? initState;

  /// Callback invoked when the element is permanently removed from the tree.
  final void Function(BindElement<T> state)? dispose;

  /// Callback invoked when a dependency of this element changes.
  final void Function(BindElement<T> state)? didChangeDependencies;

  /// Callback invoked when the parent widget rebuilds with a new configuration.
  final void Function(Binder<T> oldWidget, BindElement<T> state)?
  didUpdateWidget;

  @override
  bool updateShouldNotify(Binder<T> oldWidget) {
    return oldWidget.id != id ||
        oldWidget.global != global ||
        oldWidget.autoRemove != autoRemove ||
        oldWidget.assignId != assignId;
  }

  @override
  InheritedElement createElement() => BindElement<T>(this);
}

/// The BindElement is responsible for injecting dependencies into the widget
/// tree so that they can be observed
class BindElement<T> extends InheritedElement with ReactiveRebuildScheduler {
  BindElement(Binder<T> super.widget) {
    initState();
  }

  /// List of dispose callbacks to run when the element is unmounted.
  final disposers = <Disposer>[];

  InitBuilder<T>? _controllerBuilder;

  T? _controller;

  /// The controller instance managed by this element.
  ///
  /// Lazily initialized on first access. Throws [BindError] if
  /// no controller could be created.
  T get controller {
    if (_controller == null) {
      _controller = _controllerBuilder?.call();
      _subscribeToController();
      if (_controller == null) {
        throw BindError(controller: T, tag: widget.tag);
      }
      return _controller!;
    } else {
      return _controller!;
    }
  }

  bool? _isCreator = false;
  bool? _needStart = false;
  VoidCallback? _remove;
  Object? _filter;

  /// Initializes the dependency registration and controller builder.
  void initState() {
    widget.initState?.call(this);

    final isRegistered = Get.isRegistered<T>(tag: widget.tag);

    if (widget.global) {
      if (isRegistered) {
        if (Get.isPrepared<T>(tag: widget.tag)) {
          _isCreator = true;
        } else {
          _isCreator = false;
        }

        _controllerBuilder = () => Get.find<T>(tag: widget.tag);
      } else {
        if (widget.create == null && widget.init == null) {
          final tag = widget.tag == null ? '' : ' with tag "${widget.tag}"';
          throw FlutterError.fromParts([
            ErrorSummary('GetBuilder<$T> could not find a "$T"$tag.'),
            ErrorDescription(
              'No "$T"$tag is registered, and no `init:` was passed to '
              'create one.',
            ),
            ErrorHint(
              'Register it before this widget builds, with Get.put<$T>(...), '
              'Get.lazyPut<$T>(...) or a GetInWidget above this GetBuilder, '
              'or pass `init: $T()`.',
            ),
          ]);
        }
        T create() => (widget.create?.call(this) ?? widget.init?.call()) as T;
        _isCreator = true;
        if (widget.lazy) {
          Get.lazyPut<T>(create, tag: widget.tag);
        } else {
          Get.put<T>(create(), tag: widget.tag);
        }
        // Resolve through the container, so the widget gets the registered
        // instance (started by the container) rather than a second one.
        _controllerBuilder = () => Get.find<T>(tag: widget.tag);
      }
    } else {
      if (widget.create != null) {
        _controllerBuilder = () => widget.create!.call(this);
        Get.spawn<T>(_controllerBuilder!, tag: widget.tag, permanent: false);
      } else {
        _controllerBuilder = widget.init;
      }
      _isCreator = true;
      _needStart = true;
    }
  }

  /// Register to listen Controller's events.
  /// It gets a reference to the remove() callback, to delete the
  /// setState "link" from the Controller.
  void _subscribeToController() {
    if (widget.filter != null) {
      _filter = widget.filter!(_controller as T);
    }
    final filter = _filter != null ? _filterUpdate : getUpdate;
    final localController = _controller;

    if ((_needStart ?? false) && localController is GetLifeCycleMixin) {
      localController.onStart();
      _needStart = false;
    }

    if (localController is GetxController) {
      _remove?.call();
      _remove = (widget.id == null)
          ? localController.addListener(filter)
          : localController.addListenerId(widget.id, filter);
    } else if (localController is Listenable) {
      _remove?.call();
      localController.addListener(filter);
      _remove = () => localController.removeListener(filter);
    } else if (localController is StreamController) {
      _remove?.call();
      final stream = localController.stream.listen((_) => filter());
      _remove = () => stream.cancel();
    }
  }

  void _filterUpdate() {
    final newFilter = widget.filter!(_controller as T);
    if (newFilter != _filter) {
      _filter = newFilter;
      getUpdate();
    }
  }

  /// Disposes of the controller and cleans up all internal references.
  void dispose() {
    widget.dispose?.call(this);
    if (_isCreator! || widget.assignId) {
      if (widget.autoRemove && Get.isRegistered<T>(tag: widget.tag)) {
        Get.delete<T>(tag: widget.tag);
      }
    }

    for (final disposer in disposers) {
      disposer();
    }

    disposers.clear();

    _remove?.call();
    _controller = null;
    _isCreator = null;
    _remove = null;
    _filter = null;
    _needStart = null;
    _controllerBuilder = null;
    _controller = null;
  }

  @override
  Binder<T> get widget => super.widget as Binder<T>;

  var _dirty = false;

  @override
  void update(Binder<T> newWidget) {
    final oldWidget = widget;
    widget.didUpdateWidget?.call(oldWidget, this);
    super.update(newWidget);
    // Re-subscribe after `super.update`, so `widget.id` is the new id. This
    // used to run before it (subscribing to the old id again) and only for
    // locally created controllers, so a GetBuilder whose `id` changed kept
    // listening to the old group.
    if (oldWidget.id != newWidget.id && _controller != null) {
      _subscribeToController();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.didChangeDependencies?.call(this);
  }

  @override
  Widget build() {
    if (_dirty) {
      notifyClients(widget);
    }
    return super.build();
  }

  /// Marks the element as dirty and schedules a rebuild.
  ///
  /// Safe to trigger from `controller.update()` while another widget is
  /// building: the rebuild is then deferred until the frame ends instead of
  /// tripping Flutter's "markNeedsBuild() called during build" assertion.
  void getUpdate() {
    if (_controllerBuilder == null) {
      return; // disposed
    }
    _dirty = true;
    requestReactiveRebuild();
  }

  @override
  void notifyClients(Binder<T> oldWidget) {
    super.notifyClients(oldWidget);
    _dirty = false;
  }

  @override
  void unmount() {
    dispose();
    super.unmount();
  }
}

/// An error thrown when a [Bind] of type [T] cannot be found in the widget tree.
class BindError<T> extends Error {
  /// Creates a [BindError].
  BindError({required this.controller, required this.tag});

  /// The type of the controller that could not be found.
  final T controller;

  /// The tag used during the lookup.
  final String? tag;

  @override
  String toString() {
    if (controller == 'dynamic') {
      return '''Error: please specify type [<T>] when calling context.listen<T>() or context.find<T>() method.''';
    }

    return '''Error: No Bind<$controller>  ancestor found. To fix this, please add a Bind<$controller> widget ancestor to the current context.
      ''';
  }
}
