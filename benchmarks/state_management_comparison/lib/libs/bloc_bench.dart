import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../harness.dart';

class _Counter extends Cubit<int> {
  _Counter() : super(0);
  void set(int v) => emit(v);
}

class BlocBench implements LibBench {
  @override
  String get name => 'Bloc';

  @override
  Future<void> notify(int n) async {
    final c = _Counter();
    var seen = 0;
    final sub = c.stream.listen((_) => seen++);
    for (var i = 1; i <= n; i++) {
      c.set(i);
    }
    await until(() => seen == n);
    await sub.cancel();
    await c.close();
  }

  @override
  Future<Object> createAll(int n) async {
    final cubits = List<_Counter>.generate(n, (_) => _Counter());
    final subs = [for (final c in cubits) c.stream.listen((_) {})];
    return (cubits, subs);
  }

  @override
  Future<void> disposeAll(Object handles) async {
    final (cubits, subs) =
        handles as (List<_Counter>, List<StreamSubscription<int>>);
    await Future.wait([for (final s in subs) s.cancel()]);
    await Future.wait([for (final c in cubits) c.close()]);
  }

  // Bloc resolves dependencies through BuildContext (BlocProvider /
  // RepositoryProvider); there is no context-free container to compare.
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
  final cubit = _Counter();

  @override
  Widget build() => grid([
    for (var i = 0; i < n; i++)
      BlocBuilder<_Counter, int>(bloc: cubit, builder: (_, v) => leaf(v)),
  ]);

  @override
  void update(int i) => cubit.set(i + 1);

  @override
  Future<void> dispose() => cubit.close();
}

class _Many implements WidgetScenario {
  _Many(int n) : cubits = List.generate(n, (_) => _Counter());
  final List<_Counter> cubits;

  @override
  Widget build() => grid([
    for (final c in cubits)
      BlocBuilder<_Counter, int>(bloc: c, builder: (_, v) => leaf(v)),
  ]);

  @override
  void update(int i) => cubits[i % cubits.length].set(i + 1);

  @override
  Future<void> dispose() async {
    await Future.wait([for (final c in cubits) c.close()]);
  }
}

class _Dynamic implements DynamicScenario {
  _Dynamic(int n) : sources = List.generate(n, (_) => _Counter());
  final List<_Counter> sources;
  final selector = _Counter();

  @override
  Widget build() => grid([
    BlocBuilder<_Counter, int>(
      bloc: selector,
      builder: (_, k) => BlocBuilder<_Counter, int>(
        bloc: sources[k],
        builder: (_, v) => leaf(v),
      ),
    ),
  ]);

  @override
  void select(int k) => selector.set(k);

  @override
  void poke(int j) => sources[j].set(sources[j].state + 1);

  @override
  Future<void> dispose() async {
    await selector.close();
    await Future.wait([for (final s in sources) s.close()]);
  }
}
