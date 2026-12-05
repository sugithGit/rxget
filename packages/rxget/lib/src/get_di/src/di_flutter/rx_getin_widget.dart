import 'package:flutter/widgets.dart';

import 'get_in/get_in.dart';
import 'get_in/get_in_base.dart';

/// A widget that provides scoped dependency injection with automatic disposal.
///
/// `GetInWidget` automatically disposes injected dependencies when the widget is
/// removed from the widget tree.
///
/// Usage:
///
/// ```dart
/// GetInWidget(
///   dependencies: [
///     GetIn<MyController>(() => MyController()),
///       //Dependencies can reference previously registered ones:
///     GetIn<OtherController>(() => OtherController(Get.find<MyController>())),
///   ],
///   child: MyWidget(),
/// )
/// ```
final class GetInWidget extends StatefulWidget {
  /// Creates a GetInWidget for scoped dependency injection.
  ///
  /// [dependencies] is a list of [GetIn] configurations.
  /// Each GetIn must use a factory function: `GetIn<T>(() => T())`
  ///
  /// [child] is required.
  const GetInWidget({
    required this.child,
    required this.dependencies,
    super.key,
  });

  /// List of dependencies to inject.
  final List<GetInBase> dependencies;

  /// The child widget.
  final Widget child;

  @override
  State<GetInWidget> createState() => _GetInWidgetState();
}

class _GetInWidgetState extends State<GetInWidget> {
  /// The bindings registered in [initState].
  ///
  /// Kept here rather than read back from `widget.dependencies` in [dispose]:
  /// a parent rebuild hands this state a new [GetInWidget] with brand-new
  /// [GetIn] objects, and those never registered anything, so disposing them
  /// would leave the real registrations (and their controllers) alive.
  late final List<GetInBase> _registered;

  @override
  void initState() {
    super.initState();
    _registered = List<GetInBase>.of(widget.dependencies, growable: false);
    for (final dep in _registered) {
      dep.register();
    }
  }

  @override
  void didUpdateWidget(GetInWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(
      _sameBindings(oldWidget.dependencies, widget.dependencies),
      'GetInWidget.dependencies changed after the widget was mounted. '
      'Dependencies are registered once, in initState; to swap them, give '
      'the GetInWidget a new Key so it is recreated.',
    );
  }

  static bool _sameBindings(List<GetInBase> a, List<GetInBase> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i].toString() != b[i].toString()) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    // Reverse order: a dependency is often built from the ones listed before
    // it, so it must be closed before them.
    for (final dep in _registered.reversed) {
      dep.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
