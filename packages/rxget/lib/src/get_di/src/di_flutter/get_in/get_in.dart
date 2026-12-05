import '../../../../get_core/get_core.dart';
import '../../extension/extension_instance.dart';
import 'get_in_base.dart';

/// A configuration class for defining and managing a single dependency injection.
///
/// [T] represents the type of the dependency being registered.
///
/// This class encapsulates the logic for creating, registering, and disposing
/// a dependency, supporting both eager and lazy initialization.
final class GetIn<T> implements GetInBase {
  /// Creates a [GetIn] configuration.
  ///
  /// [builder] is a factory function that returns an instance of [T].
  /// This function is invoked when the dependency is requested (if [lazy] is true)
  /// or immediately upon registration (if [lazy] is false).
  ///
  /// [lazy] determines whether the dependency is initialized lazily.
  /// Defaults to `true`.
  ///
  /// [tag] is an optional string identifier for grouping or distinguishing
  /// multiple dependencies of the same type.
  ///
  /// Example Usage:
  /// ```dart
  /// GetIn<MyController>(() => MyController());
  /// GetIn<Service>(() => Service(), lazy: false, tag: 'core');
  /// ```
  GetIn(
    this._builder, {
    this.lazy = true,
    this.tag,
  }) : assert(
         T != dynamic,
         'GetIn<dynamic> detected. You likely used "List<GetIn>" which infers dynamic. Use "List<GetInBase>" or explicitly specify the type "GetIn<MyType>"',
       );

  /// The factory function used to create the dependency instance.
  final T Function() _builder;

  /// Whether the dependency should be lazily loaded.
  ///
  /// If `true`, the [_builder] is not called until the dependency is first used.
  /// If `false`, the [_builder] is called immediately upon registration.
  final bool lazy;

  /// An optional unique identifier for this dependency.
  ///
  /// Useful when registering multiple instances of the same type [T].
  final String? tag;

  /// One entry per active [register] call that holds a share of a scoped
  /// registration. Empty when nothing is held (not registered, fully
  /// disposed, or the type was registered outside any scope with
  /// `Get.put`/`Get.lazyPut`, which a scope never deletes).
  ///
  /// ## Ownership
  ///
  /// Scopes asking for the same type and [tag] share one instance, created by
  /// the first of them. It is deleted when the **last** of them is disposed:
  ///
  /// ```text
  /// Page 1 (creates C) → Page 1 again (shares C) → pop → C untouched
  ///                                              → pop → C closed & deleted
  /// ```
  ///
  /// The order does not matter: if the first page is removed while the second
  /// is still open, `C` stays alive until the second one goes too.
  ///
  /// The same [GetIn] object may be reused by several `GetInWidget`s (for
  /// example a `static final` binding). A second [register] on it creates
  /// nothing; it only records one more user, and each [dispose] removes one.
  /// Since both widgets call [dispose] on the same object it cannot tell them
  /// apart, so counting is what guarantees that closing the second page never
  /// disposes the instance the first page is still using.
  final List<Object> _leases = <Object>[];

  @override
  void register() {
    _registerLogic();
  }

  @override
  void dispose() {
    _disposeLogic();
  }

  @override
  String toString() {
    return 'GetIn<$T>(tag: $tag, lazy: $lazy)';
  }
}

/// A private extension to encapsulate the implementation details of [GetIn].
extension _GetInLogic<T> on GetIn<T> {
  void _registerLogic() {
    final lease = Get.acquireScoped<T>(_builder, lazy: lazy, tag: tag);
    if (lease != null) {
      _leases.add(lease);
    }
  }

  void _disposeLogic() {
    if (_leases.isNotEmpty) {
      Get.releaseScoped<T>(_leases.removeLast(), tag: tag);
    }
  }
}
