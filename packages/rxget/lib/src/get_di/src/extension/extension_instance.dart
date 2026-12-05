import 'dart:async';

import 'package:flutter/material.dart';

import '../../../get_core/get_core.dart';
import '../../../get_instance/src/lifecycle.dart';

/// Holds metadata about a registered dependency instance.
///
/// This class provides detailed information about how an instance
/// was registered, whether it is initialized, and its lifecycle status.
class InstanceInfo {
  /// Creates an [InstanceInfo] with the given lifecycle flags.
  const InstanceInfo({
    required this.isPermanent,
    required this.isSingleton,
    required this.isRegistered,
    required this.isPrepared,
    required this.isInit,
  });

  /// Whether the instance is marked as permanent (not auto-disposed).
  final bool? isPermanent;

  /// Whether the instance is a singleton (shared across all callers).
  final bool? isSingleton;

  /// Whether the instance was registered with a factory (non-singleton).
  bool get isCreate => !isSingleton!;

  /// Whether the instance type is currently registered with Get.
  final bool isRegistered;

  /// Whether the instance has a lazy builder registered but not yet initialized.
  final bool isPrepared;

  /// Whether the instance has been initialized (its builder has been called).
  final bool? isInit;

  @override
  String toString() {
    return 'InstanceInfo(isPermanent: $isPermanent, isSingleton: $isSingleton, isRegistered: $isRegistered, isPrepared: $isPrepared, isInit: $isInit)';
  }
}

extension ResetInstance on GetInterface {
  /// Clears all registered instances (and/or tags).
  /// Even the persistent ones.
  /// This should be used at the end or tearDown of unit tests.
  ///
  /// `clearFactory` clears the callbacks registered by [lazyPut]
  /// `clearRouteBindings` clears Instances associated with routes.
  ///
  ///
  /// Every instance that was already created and mixes in
  /// [GetLifeCycleMixin] has its `onDelete()` (and therefore `onClose()`)
  /// called before the registry is cleared, most recently registered first,
  /// so workers, streams and Rx variables owned by those controllers are
  /// released instead of leaking between tests.
  bool resetInstance({
    @Deprecated('Has no effect: rxget has no route bindings.')
    bool clearRouteBindings = true,
  }) {
    final builders = Inst._singl.values.toList(growable: false).reversed;
    Inst._singl.clear();
    for (final builder in builders) {
      final instance = builder.dependency;
      if (instance is GetLifeCycleMixin && !instance.isClosed) {
        instance.onDelete();
      }
    }
    return true;
  }
}

/// Extension on [GetInterface] that provides dependency injection methods.
///
/// This extension adds `put`, `find`, `delete`, `lazyPut`, and other
/// instance management methods to the [GetInterface].
extension Inst on GetInterface {
  /// Shorthand for [find]. Allows calling `Get<MyClass>()` instead of `Get.find<MyClass>()`.
  T call<T>() => find<T>();

  /// Every registration, keyed by `(Type, tag)`.
  ///
  /// A record key (rather than `"$Type$tag"`) means a lookup never builds a
  /// string, and `Foo` tagged `"Bar"` can no longer collide with a type
  /// called `FooBar`.
  static final Map<_InstanceKey, _InstanceBuilderFactory> _singl = {};

  /// Registers an instance of type [S] into the dependency injection system.
  ///
  /// The [dependency] is immediately available via `Get.find<S>()`.
  /// - [tag]: optional string to differentiate multiple instances of the same type.
  /// - [permanent]: if `true`, the instance will not be removed by smart management.
  S put<S>(
    S dependency, {
    String? tag,
    bool permanent = false,
  }) {
    assert(() {
      final existing = _singl[_getKey(S, tag)];
      if (existing != null && !existing.isDirty) {
        Get.log(
          'Get.put<$S>(${tag == null ? '' : 'tag: "$tag"'}) was ignored because '
          '"$S" is already registered; the existing instance is returned. '
          'Use Get.replace<$S>() to swap it, or Get.delete<$S>() first.',
        );
      }
      return true;
    }(), 'put');
    _insert(
      isSingleton: true,
      name: tag,
      permanent: permanent,
      builder: () => dependency,
    );
    return find<S>(tag: tag);
  }

  /// Creates a new Instance<S> lazily from the `<S>builder()` callback.
  ///
  /// The first time you call `Get.find()`, the `builder()` callback will create
  /// the Instance and persisted as a Singleton (like you would
  /// use `Get.put()`).
  ///
  /// Using `Get.smartManagement` as [SmartManagement.keepFactory] has
  /// the same outcome as using `fenix:true` :
  /// The internal register of `builder()` will remain in memory to recreate
  /// the Instance if the Instance has been removed with `Get.delete()`.
  /// Therefore, future calls to `Get.find()` will return the same Instance.
  ///
  /// If you need to make use of GetxController's life-cycle
  /// (`onInit(), onStart(), onClose()`) [fenix] is a great choice to mix with
  /// `GetBuilder()` and `GetX()` widgets, and/or `GetMaterialApp` Navigation.
  ///
  /// You could use `Get.lazyPut(fenix:true)` in your app's `main()` instead
  /// of `Bindings()` for each `GetPage`.
  /// And the memory management will be similar.
  ///
  /// Subsequent calls to `Get.lazyPut()` with the same parameters
  /// (<[S]> and optionally [tag] will **not** override the original).
  void lazyPut<S>(
    InstanceBuilderCallback<S> builder, {
    String? tag,
    bool? fenix,
    bool permanent = false,
  }) {
    _insert(
      isSingleton: true,
      name: tag,
      permanent: permanent,
      builder: builder,
      fenix: fenix ?? Get.smartManagement == SmartManagement.keepFactory,
    );
  }

  /// Creates a new Class Instance [S] from the builder callback[S].
  /// Every time [find]<[S]>() is used, it calls the builder method to generate
  /// a new Instance [S].
  /// It also registers each `instance.onClose()` with the current
  /// Route `Get.reference` to keep the lifecycle active.
  /// Is important to know that the instances created are only stored per Route.
  /// So, if you call `Get.delete<T>()` the "instance factory" used in this
  /// method (`Get.spawn<T>()`) will be removed, but NOT the instances
  /// already created by it.
  ///
  /// Example:
  ///
  /// ```Get.spawn(() => Repl());
  /// Repl a = find();
  /// Repl b = find();
  /// print(a==b); (false)```
  void spawn<S>(
    InstanceBuilderCallback<S> builder, {
    String? tag,
    bool permanent = true,
  }) {
    _insert(
      isSingleton: false,
      name: tag,
      builder: builder,
      permanent: permanent,
    );
  }

  /// Injects the Instance [S] builder into the `_singleton` HashMap.
  void _insert<S>({
    required InstanceBuilderCallback<S> builder,
    bool? isSingleton,
    String? name,
    bool permanent = false,
    bool fenix = false,
  }) {
    final key = _getKey(S, name);

    _InstanceBuilderFactory<S>? dep;
    if (_singl.containsKey(key)) {
      final newDep = _singl[key];
      if (newDep == null || !newDep.isDirty) {
        return;
      } else {
        dep = newDep as _InstanceBuilderFactory<S>;
      }
    }
    _singl[key] = _InstanceBuilderFactory<S>(
      isSingleton: isSingleton,
      builderFunc: builder,
      permanent: permanent,
      isInit: false,
      fenix: fenix,
      tag: name,
      lateRemove: dep,
    );
  }

  /// Initializes the dependencies for a Class Instance [S] (or tag),
  /// If its a Controller, it starts the lifecycle process.
  /// Optionally associating the current Route to the lifetime of the instance,
  /// if `Get.smartManagement` is marked as [SmartManagement.full] or
  /// [SmartManagement.keepFactory]
  /// Only flags `isInit` if it's using `Get.create()`
  /// (not for Singletons access).
  /// Returns the instance if not initialized, required for Get.create() to
  /// work properly.
  S? _initDependencies<S>(_InstanceBuilderFactory dep, {String? name}) {
    if (dep.isInit) {
      return null;
    }
    if (dep.isSingleton ?? false) {
      dep.isInit = true;
    }
    return _startController<S>(dep, tag: name);
  }

  /// Returns detailed [InstanceInfo] about the registered instance of type [S].
  ///
  /// - [tag]: optional tag used during registration.
  InstanceInfo getInstanceInfo<S>({String? tag}) {
    final build = _getDependency<S>(tag: tag);

    return InstanceInfo(
      isPermanent: build?.permanent,
      isSingleton: build?.isSingleton,
      isRegistered: isRegistered<S>(tag: tag),
      isPrepared: !(build?.isInit ?? true),
      isInit: build?.isInit,
    );
  }

  _InstanceBuilderFactory? _getDependency<S>({String? tag, String? key}) {
    final newKey = _resolveKey(S, tag, key);
    final dep = newKey == null ? null : _singl[newKey];
    if (dep == null) {
      if (Get.isLogEnable) {
        Get.log('Instance "${key ?? _describe(S, tag)}" is not registered.');
      }
    }
    return dep;
  }

  /// Marks the instance of type [S] as dirty, allowing it to be re-created
  /// on the next `find` call. Permanent instances are not affected.
  void markAsDirty<S>({String? tag, String? key}) {
    final newKey = _resolveKey(S, tag, key);
    final dep = newKey == null ? null : _singl[newKey];
    if (dep != null && !dep.permanent) {
      dep.isDirty = true;
    }
  }

  /// Initializes the controller
  S _startController<S>(_InstanceBuilderFactory dep, {String? tag}) {
    final i = dep.getDependency() as S;
    if (i is GetLifeCycleMixin) {
      i.onStart();
      if (tag == null) {
        if (Get.isLogEnable) {
          Get.log('Instance "$S" has been initialized');
        }
      } else {
        if (Get.isLogEnable) {
          Get.log('Instance "$S" with tag "$tag" has been initialized');
        }
      }
    }
    return i;
  }

  /// Returns the existing instance of type [S] if registered, otherwise
  /// creates and registers a new one using [dep].
  S putOrFind<S>(InstanceBuilderCallback<S> dep, {String? tag}) {
    if (isRegistered<S>(tag: tag)) {
      return find<S>(tag: tag);
    }
    return put(dep(), tag: tag);
  }

  /// Finds the registered type <[S]> (or [tag])
  /// In case of using Get.create to register a type <[S]> or [tag],
  /// it will create an instance each time you call [find].
  /// If the registered type <[S]> (or [tag]) is a Controller,
  /// it will initialize it's lifecycle.
  S find<S>({String? tag}) {
    // One hash lookup on the hot path. `find` runs from build methods, so it
    // should not build strings or look the key up several times.
    final dep = _lookup<S>(tag);
    if (dep == null) {
      final tagged = tag == null ? '' : ' with tag "$tag"';
      final tagArg = tag == null ? '' : ', tag: "$tag"';
      throw Exception(
        '"$S"$tagged not found. Register it first with '
        '"Get.put<$S>(...$tagArg)", "Get.lazyPut<$S>(() => ...$tagArg)" or a '
        '"GetInWidget" above this widget.',
      );
    }

    // The lifecycle starts inside `_initDependencies`, which also returns the
    // new instance so that factories registered with `spawn` work.
    final i = _initDependencies<S>(dep, name: tag);
    return i ?? dep.getDependency() as S;
  }

  /// The findOrNull method will return the instance if it is registered;
  /// otherwise, it will return null.
  S? findOrNull<S>({String? tag}) {
    final dep = _lookup<S>(tag);
    if (dep == null) {
      return null;
    }
    final i = _initDependencies<S>(dep, name: tag);
    return i ?? dep.getDependency() as S;
  }

  /// Replace a parent instance of a class in dependency management
  /// with a [child] instance
  /// - [tag] optional, if you use a [tag] to register the Instance.
  void replace<P>(P child, {String? tag}) {
    final info = getInstanceInfo<P>(tag: tag);
    final permanent = info.isPermanent ?? false;
    delete<P>(tag: tag, force: permanent);
    put(child, tag: tag, permanent: permanent);
  }

  /// Replaces a parent instance with a new Instance<P> lazily from the
  /// `<P>builder()` callback.
  /// - [tag] optional, if you use a [tag] to register the Instance.
  /// - [fenix] optional
  ///
  ///  Note: if fenix is not provided it will be set to true if
  /// the parent instance was permanent
  void lazyReplace<P>(
    InstanceBuilderCallback<P> builder, {
    String? tag,
    bool? fenix,
  }) {
    final info = getInstanceInfo<P>(tag: tag);
    final permanent = info.isPermanent ?? false;
    delete<P>(tag: tag, force: permanent);
    lazyPut(builder, tag: tag, fenix: fenix ?? permanent);
  }

  /// Generates the key based on [type] (and optionally a [name])
  /// to register an Instance Builder in the hashmap.
  _InstanceKey _getKey(Type type, String? name) => (type, name);

  /// Human-readable form of a key, used in logs and error messages.
  String _describe(Type type, String? tag) =>
      tag == null ? '$type' : '$type (tag: "$tag")';

  /// Resolves the key for a lookup. [legacyKey] is the deprecated string form
  /// (`"$Type$tag"`) that `delete`, `reload` and `markAsDirty` still accept.
  _InstanceKey? _resolveKey(Type type, String? tag, String? legacyKey) {
    if (legacyKey == null) {
      return _getKey(type, tag);
    }
    for (final k in _singl.keys) {
      if ('${k.$1}${k.$2 ?? ''}' == legacyKey) {
        return k;
      }
    }
    return null;
  }

  /// Delete registered Class Instance [S] (or [tag]) and, closes any open
  /// controllers `DisposableInterface`, cleans up the memory
  ///
  /// /// Deletes the Instance<[S]>, cleaning the memory.
  //  ///
  //  /// - [tag] Optional "tag" used to register the Instance
  //  /// - [key] For internal usage, is the processed key used to register
  //  ///   the Instance. **don't use** it unless you know what you are doing.

  /// Deletes the Instance<[S]>, cleaning the memory and closes any open
  /// controllers (`DisposableInterface`).
  ///
  /// - [tag] Optional "tag" used to register the Instance
  /// - [key] For internal usage, is the processed key used to register
  ///   the Instance. **don't use** it unless you know what you are doing.
  /// - [force] Will delete an Instance even if marked as `permanent`.
  bool delete<S>({
    String? tag,
    @Deprecated('Use the type argument and `tag` instead.') String? key,
    bool force = false,
  }) {
    final newKey = _resolveKey(S, tag, key);
    final dep = newKey == null ? null : _singl[newKey];
    if (newKey == null || dep == null) {
      if (Get.isLogEnable) {
        Get.log('Instance "${key ?? _describe(S, tag)}" already removed.');
      }
      return false;
    }
    return _deleteKey(newKey, dep, force: force);
  }

  bool _deleteKey(
    _InstanceKey newKey,
    _InstanceBuilderFactory dep, {
    required bool force,
  }) {
    final name = _describe(newKey.$1, newKey.$2);
    final _InstanceBuilderFactory builder;
    if (dep.isDirty) {
      builder = dep.lateRemove ?? dep;
    } else {
      builder = dep;
    }

    if (builder.permanent && !force) {
      Get.log(
        //
        // ignore: lines_longer_than_80_chars
        '"$name" has been marked as permanent, SmartManagement is not authorized to delete it.',
        isError: true,
      );
      return false;
    }
    final i = builder.dependency;

    if (i is GetLifeCycleMixin) {
      i.onDelete();
      if (Get.isLogEnable) {
        Get.log('"$name" onDelete() called');
      }
    }

    if (builder.fenix) {
      builder
        ..dependency = null
        ..isInit = false;
      return true;
    } else {
      if (dep.lateRemove != null) {
        dep.lateRemove = null;
        if (Get.isLogEnable) {
          Get.log('"$name" deleted from memory');
        }
        return false;
      } else {
        _singl.remove(newKey);
        if (Get.isLogEnable) {
          Get.log('"$name" deleted from memory');
        }
        return true;
      }
    }
  }

  /// Delete all registered Class Instances and, closes any open
  /// controllers `DisposableInterface`, cleans up the memory
  ///
  /// - [force] Will delete the Instances even if marked as `permanent`.
  void deleteAll({bool force = false}) {
    // Most recently registered first, so a controller is closed before the
    // services it was built from.
    for (final key in _singl.keys.toList().reversed) {
      final dep = _singl[key];
      if (dep != null) {
        _deleteKey(key, dep, force: force);
      }
    }
  }

  /// Reloads all registered instances by clearing their cached values.
  ///
  /// The next call to `find` will re-create each instance from its builder.
  /// - [force]: if `true`, even permanent instances will be reloaded.
  void reloadAll({bool force = false}) {
    _singl.forEach((key, value) {
      if (value.permanent && !force) {
        if (Get.isLogEnable) {
          Get.log('Instance "$key" is permanent. Skipping reload');
        }
      } else {
        value
          ..dependency = null
          ..isInit = false;
        if (Get.isLogEnable) {
          Get.log('Instance "$key" was reloaded.');
        }
      }
    });
  }

  /// Reloads a specific registered instance of type [S].
  ///
  /// Clears the cached value so the next `find` call re-creates it.
  /// - [tag]: optional tag used during registration.
  /// - [key]: internal key (advanced usage).
  /// - [force]: if `true`, reloads even if the instance is permanent.
  void reload<S>({
    String? tag,
    @Deprecated('Use the type argument and `tag` instead.') String? key,
    bool force = false,
  }) {
    final newKey = key ?? _describe(S, tag);

    final builder = _getDependency<S>(tag: tag, key: key);
    if (builder == null) {
      return;
    }

    if (builder.permanent && !force) {
      Get.log(
        '''Instance "$newKey" is permanent. Use [force = true] to force the restart.''',
        isError: true,
      );
      return;
    }

    final i = builder.dependency;

    if (i is GetLifeCycleMixin) {
      i.onDelete();
      if (Get.isLogEnable) {
        Get.log('"$newKey" onDelete() called');
      }
    }

    builder
      ..dependency = null
      ..isInit = false;
    if (Get.isLogEnable) {
      Get.log('Instance "$newKey" was restarted.');
    }
  }

  /// Check if a Class Instance<[S]> (or [tag]) is registered in memory.
  /// - [tag] is optional, if you used a [tag] to register the Instance.
  bool isRegistered<S>({String? tag}) => _lookup<S>(tag) != null;

  /// The registration for [S] and [tag].
  ///
  /// A nullable type argument resolves to the registration of its
  /// non-nullable type, so `Service? s = Get.find();` finds a `Service`
  /// registered with `Get.put(Service())`. That fallback runs only after the
  /// direct lookup missed and only for nullable types, so the hot path stays a
  /// single hash lookup.
  _InstanceBuilderFactory? _lookup<S>(String? tag) {
    final dep = _singl[_getKey(S, tag)];
    // `null is S` is true exactly when S is nullable (S?, dynamic, Object?).
    if (dep != null || null is! S) {
      return dep;
    }
    final name = '$S';
    if (!name.endsWith('?')) {
      return null; // dynamic, Object?...
    }
    final base = name.substring(0, name.length - 1);
    for (final entry in _singl.entries) {
      if (entry.key.$2 == tag && '${entry.key.$1}' == base) {
        return entry.value;
      }
    }
    return null;
  }

  /// Checks if a lazy factory callback `Get.lazyPut()` that returns an
  /// Instance<[S]> is registered in memory.
  /// - [tag] is optional, if you used a [tag] to register the lazy Instance.
  bool isPrepared<S>({String? tag}) {
    final builder = _singl[_getKey(S, tag)];
    return builder != null && !builder.isInit;
  }
}

/// Widget-scoped registrations (`GetIn` / `GetInWidget` / `useGetIn`).
///
/// Not exported from `package:rxget/rxget.dart`; only `GetIn` uses it.
///
/// ## Ownership rule
///
/// The first scope to register a type creates the instance. Every later scope
/// that asks for the same type and tag **shares** that instance instead of
/// creating its own. The instance is deleted when the **last** of those scopes
/// is disposed, whichever order they are disposed in:
///
/// * Page 1 → Page 1 again → pop: the second page releases its reference, the
///   controller created by the first page stays alive and untouched.
/// * Pop the first page too: the last reference goes, the controller is
///   closed and deleted.
/// * First page removed while the second is still open (`pushReplacement`,
///   `removeUntil`...): the controller stays alive for the second page.
///
/// An instance registered outside a scope (`Get.put`, `Get.lazyPut`) is never
/// deleted by a scope; scopes that find it simply use it.
extension ScopedRegistration on GetInterface {
  /// Registers [builder] for [S] (or joins the existing scoped registration)
  /// and returns a lease to hand back to [releaseScoped].
  ///
  /// Returns `null` when [S] is registered by something other than a scope;
  /// that registration is left alone.
  Object? acquireScoped<S>(
    InstanceBuilderCallback<S> builder, {
    required bool lazy,
    String? tag,
  }) {
    final key = _getKey(S, tag);
    final existing = Inst._singl[key];
    if (existing != null) {
      final lease = existing.scopeLease;
      if (lease == null) {
        return null;
      }
      lease.holders++;
      return lease;
    }
    if (lazy) {
      lazyPut<S>(builder, tag: tag, fenix: false);
    } else {
      put<S>(builder(), tag: tag);
    }
    return Inst._singl[key]!.scopeLease = _ScopeLease();
  }

  /// Releases a lease from [acquireScoped]; deletes the instance when it was
  /// the last one.
  ///
  /// A lease that no longer matches the current registration (after
  /// `Get.reset`, `Get.delete` or `Get.replace`) is ignored, so it can never
  /// delete an instance registered since.
  void releaseScoped<S>(Object lease, {String? tag}) {
    if (lease is! _ScopeLease || lease.holders == 0) {
      return;
    }
    lease.holders--;
    if (lease.holders > 0) {
      return;
    }
    final current = Inst._singl[_getKey(S, tag)];
    if (current != null && identical(current.scopeLease, lease)) {
      delete<S>(tag: tag);
    }
  }
}

/// Reference count shared by every scope using one registration.
class _ScopeLease {
  int holders = 1;
}

/// Registry key: the registered type plus its optional tag.
typedef _InstanceKey = (Type, String?);

/// A synchronous factory callback that returns an instance of type [S].
typedef InstanceBuilderCallback<S> = S Function();

/// A factory callback that receives a [BuildContext] and returns an instance of [S].
typedef InstanceCreateBuilderCallback<S> = S Function(BuildContext _);

/// An asynchronous factory callback that returns a [Future] of type [S].
/// Internal class to register instances with `Get.put<S>()`.
class _InstanceBuilderFactory<S> {
  _InstanceBuilderFactory({
    required this.isSingleton,
    required this.builderFunc,
    required this.permanent,
    required this.isInit,
    required this.fenix,
    required this.tag,
    required this.lateRemove,
  });

  /// Marks the Builder as a single instance.
  /// For reusing [dependency] instead of [builderFunc]
  bool? isSingleton;

  /// When fenix mode is available, when a new instance is need
  /// Instance manager will recreate a new instance of S
  bool fenix;

  /// Stores the actual object instance when [isSingleton]=true.
  S? dependency;

  /// Generates (and regenerates) the instance when [isSingleton]=false.
  /// Usually used by factory methods
  InstanceBuilderCallback<S> builderFunc;

  /// Flag to persist the instance in memory,
  /// without considering `Get.smartManagement`
  bool permanent = false;

  bool isInit = false;

  _InstanceBuilderFactory<S>? lateRemove;

  bool isDirty = false;

  String? tag;

  /// Set when the registration was made by a widget scope; see
  /// [ScopedRegistration].
  _ScopeLease? scopeLease;

  void _showInitLog() {
    if (tag == null) {
      if (Get.isLogEnable) {
        Get.log('Instance "$S" has been created');
      }
    } else {
      if (Get.isLogEnable) {
        Get.log('Instance "$S" has been created with tag "$tag"');
      }
    }
  }

  /// Gets the actual instance by it's [builderFunc] or the persisted instance.
  S getDependency() {
    if (isSingleton!) {
      if (dependency == null) {
        _showInitLog();
        dependency = builderFunc();
      }
      return dependency!;
    } else {
      return builderFunc();
    }
  }
}
