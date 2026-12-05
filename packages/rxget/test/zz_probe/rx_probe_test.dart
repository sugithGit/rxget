import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';
class U { U(this.name); String name; }
void main() {
  test('refresh/trigger/update semantics', () async {
    final s = 2.obs;
    final got = <String>[];
    ever<int>(s, (v) => got.add('$v'));
    s.value = 2; await Future<void>.delayed(Duration.zero); got.add('|same');
    s.trigger(2); await Future<void>.delayed(Duration.zero); got.add('|trigger');
    s.refresh(); await Future<void>.delayed(Duration.zero); got.add('|refresh');
    print(got);
    final u = U('a').obs;
    var n = 0;
    ever(u, (_) => n++);
    u.update((x) => x!..name = 'b'); await Future<void>.delayed(Duration.zero);
    u.update((x) => x!..name = 'c'); await Future<void>.delayed(Duration.zero);
    print('update notifications=$n');
  });
  testWidgets('trigger rebuilds obx', (tester) async {
    final s = 2.obs; var builds = 0;
    await tester.pumpWidget(MaterialApp(home: Obx(() { builds++; return Text('${s.value}'); })));
    s.trigger(2); await tester.pump();
    print('obx builds after trigger=$builds');
  });
}
