import 'package:flutter/widgets.dart';
import 'package:rxget/rxget.dart';

import '../harness.dart';

class _Service {}

class RxgetBench implements LibBench {
  @override
  String get name => 'rxget';

  @override
  Future<void> notify(int n) async {
    final x = RxInt(0);
    var seen = 0;
    final w = ever<int>(x, (_) => seen++);
    for (var i = 1; i <= n; i++) {
      x.value = i;
    }
    await until(() => seen == n);
    w.dispose();
    x.close();
  }

  @override
  Future<Object> createAll(int n) async {
    final values = List<RxInt>.generate(n, (_) => RxInt(0));
    final workers = [for (final v in values) ever<int>(v, (_) {})];
    return (values, workers);
  }

  @override
  Future<void> disposeAll(Object handles) async {
    final (values, workers) = handles as (List<RxInt>, List<Worker>);
    for (final w in workers) {
      w.dispose();
    }
    for (final v in values) {
      v.close();
    }
  }

  @override
  int Function(int n) get diLookup => (n) {
    Get.put(_Service());
    var h = 0;
    for (var i = 0; i < n; i++) {
      h ^= identityHashCode(Get.find<_Service>());
    }
    Get.delete<_Service>();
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
  final value = RxInt(0);

  @override
  Widget build() => grid([
    for (var i = 0; i < n; i++) Obx(() => leaf(value.value)),
  ]);

  @override
  void update(int i) => value.value = i + 1;

  @override
  Future<void> dispose() async => value.close();
}

class _Many implements WidgetScenario {
  _Many(int n) : values = List.generate(n, (_) => RxInt(0));
  final List<RxInt> values;

  @override
  Widget build() => grid([
    for (final v in values) Obx(() => leaf(v.value)),
  ]);

  @override
  void update(int i) => values[i % values.length].value = i + 1;

  @override
  Future<void> dispose() async {
    for (final v in values) {
      v.close();
    }
  }
}

class _Dynamic implements DynamicScenario {
  _Dynamic(int n) : sources = List.generate(n, (_) => RxInt(0));
  final List<RxInt> sources;
  final selector = RxInt(0);

  @override
  Widget build() => grid([Obx(() => leaf(sources[selector.value].value))]);

  @override
  void select(int k) => selector.value = k;

  @override
  void poke(int j) => sources[j].value++;

  @override
  Future<void> dispose() async {
    selector.close();
    for (final s in sources) {
      s.close();
    }
  }
}
