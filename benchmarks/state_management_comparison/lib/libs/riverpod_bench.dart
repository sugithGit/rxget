import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../harness.dart';

class _Counter extends Notifier<int> {
  @override
  int build() => 0;
  void set(int v) => state = v;
}

class _FamilyCounter extends Notifier<int> {
  _FamilyCounter(this.id);
  final int id;
  @override
  int build() => 0;
  void set(int v) => state = v;
}

class _Service {}

final _serviceProvider = Provider<_Service>((ref) => _Service());

class RiverpodBench implements LibBench {
  @override
  String get name => 'Riverpod';

  @override
  Future<void> notify(int n) async {
    final container = ProviderContainer();
    final p = NotifierProvider<_Counter, int>(_Counter.new);
    var seen = 0;
    final sub = container.listen<int>(p, (_, _) => seen++);
    final notifier = container.read(p.notifier);
    for (var i = 1; i <= n; i++) {
      notifier.set(i);
    }
    await until(() => seen == n);
    sub.close();
    container.dispose();
  }

  @override
  Future<Object> createAll(int n) async {
    final container = ProviderContainer();
    final subs = <ProviderSubscription<int>>[];
    for (var i = 0; i < n; i++) {
      final p = NotifierProvider<_Counter, int>(_Counter.new);
      subs.add(container.listen<int>(p, (_, _) {}));
    }
    return (container, subs);
  }

  @override
  Future<void> disposeAll(Object handles) async {
    final (container, subs) =
        handles as (ProviderContainer, List<ProviderSubscription<int>>);
    for (final s in subs) {
      s.close();
    }
    container.dispose();
  }

  @override
  int Function(int n) get diLookup => (n) {
    final container = ProviderContainer();
    var h = 0;
    for (var i = 0; i < n; i++) {
      h ^= identityHashCode(container.read(_serviceProvider));
    }
    container.dispose();
    return h;
  };

  @override
  WidgetScenario shared(int widgets) => _Shared(widgets);

  @override
  WidgetScenario many(int widgets) => _Many(widgets);

  @override
  DynamicScenario dynamicDeps(int sources) => _Dynamic(sources);
}

class _Shared implements WidgetScenario {
  _Shared(this.n);
  final int n;
  final container = ProviderContainer();
  final p = NotifierProvider<_Counter, int>(_Counter.new);

  @override
  Widget build() => UncontrolledProviderScope(
    container: container,
    child: grid([
      for (var i = 0; i < n; i++)
        Consumer(builder: (_, ref, _) => leaf(ref.watch(p))),
    ]),
  );

  @override
  void update(int i) => container.read(p.notifier).set(i + 1);

  @override
  Future<void> dispose() async => container.dispose();
}

class _Many implements WidgetScenario {
  _Many(this.n);
  final int n;
  final container = ProviderContainer();
  final family = NotifierProvider.family<_FamilyCounter, int, int>(
    _FamilyCounter.new,
  );

  @override
  Widget build() => UncontrolledProviderScope(
    container: container,
    child: grid([
      for (var i = 0; i < n; i++)
        Consumer(builder: (_, ref, _) => leaf(ref.watch(family(i)))),
    ]),
  );

  @override
  void update(int i) => container.read(family(i % n).notifier).set(i + 1);

  @override
  Future<void> dispose() async => container.dispose();
}

class _Dynamic implements DynamicScenario {
  _Dynamic(this.n);
  final int n;
  final container = ProviderContainer();
  final sources = NotifierProvider.family<_FamilyCounter, int, int>(
    _FamilyCounter.new,
  );
  final selector = NotifierProvider<_Counter, int>(_Counter.new);

  @override
  Widget build() => UncontrolledProviderScope(
    container: container,
    child: grid([
      Consumer(
        builder: (_, ref, _) => leaf(ref.watch(sources(ref.watch(selector)))),
      ),
    ]),
  );

  @override
  void select(int k) => container.read(selector.notifier).set(k);

  @override
  void poke(int j) {
    final notifier = container.read(sources(j).notifier);
    notifier.set(container.read(sources(j)) + 1);
  }

  @override
  Future<void> dispose() async => container.dispose();
}
