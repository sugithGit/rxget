import 'package:flutter/widgets.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mobx/mobx.dart';

import '../harness.dart';

class MobxBench implements LibBench {
  @override
  String get name => 'MobX';

  @override
  Future<void> notify(int n) async {
    final x = Observable<int>(0);
    var seen = 0;
    final dispose = reaction<int>((_) => x.value, (_) => seen++);
    for (var i = 1; i <= n; i++) {
      runInAction(() => x.value = i);
    }
    await until(() => seen == n);
    dispose();
  }

  @override
  Future<Object> createAll(int n) async {
    final values = List<Observable<int>>.generate(n, (_) => Observable(0));
    final disposers = [
      for (final v in values) reaction<int>((_) => v.value, (_) {}),
    ];
    return (values, disposers);
  }

  @override
  Future<void> disposeAll(Object handles) async {
    final (_, disposers) =
        handles as (List<Observable<int>>, List<ReactionDisposer>);
    for (final d in disposers) {
      d();
    }
  }

  // MobX is a reactivity library only; it has no dependency container.
  @override
  int Function(int n)? get diLookup => null;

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
  final value = Observable<int>(0);

  @override
  Widget build() => grid([
    for (var i = 0; i < n; i++) Observer(builder: (_) => leaf(value.value)),
  ]);

  @override
  void update(int i) => runInAction(() => value.value = i + 1);

  @override
  Future<void> dispose() async {}
}

class _Many implements WidgetScenario {
  _Many(int n) : values = List.generate(n, (_) => Observable<int>(0));
  final List<Observable<int>> values;

  @override
  Widget build() => grid([
    for (final v in values) Observer(builder: (_) => leaf(v.value)),
  ]);

  @override
  void update(int i) =>
      runInAction(() => values[i % values.length].value = i + 1);

  @override
  Future<void> dispose() async {}
}

class _Dynamic implements DynamicScenario {
  _Dynamic(int n) : sources = List.generate(n, (_) => Observable<int>(0));
  final List<Observable<int>> sources;
  final selector = Observable<int>(0);

  @override
  Widget build() =>
      grid([Observer(builder: (_) => leaf(sources[selector.value].value))]);

  @override
  void select(int k) => runInAction(() => selector.value = k);

  @override
  void poke(int j) => runInAction(() => sources[j].value++);

  @override
  Future<void> dispose() async {}
}
