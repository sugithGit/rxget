// Backward-compatibility suite for reactive types, streams and workers.
//
// Written the way 1.0.0 code was written (including awaiting a microtask
// after writes before checking worker results). Must pass on the 1.0.0
// implementation and on the current one.
//
// One write per line keeps the sequence of notifications easy to follow.
// ignore_for_file: cascade_invocations

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class User {
  User(this.name, [this.age = 0]);
  String name;
  int age;

  Map<String, dynamic> toJson() => {'name': name, 'age': age};
}

/// Counts notifications of [rx].
int Function() countNotifications(GetListenable<Object?> rx) {
  var n = 0;
  rx.addListener(() => n++);
  return () => n;
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('.obs and constructors', () {
    test('primitive .obs produce typed Rx', () {
      expect(1.obs, isA<RxInt>());
      expect(1.5.obs, isA<RxDouble>());
      expect('a'.obs, isA<RxString>());
      expect(true.obs, isA<RxBool>());
      expect([1].obs, isA<RxList<int>>());
      expect({'a': 1}.obs, isA<RxMap<String, int>>());
      expect({1}.obs, isA<RxSet<int>>());
      expect(User('x').obs, isA<Rx<User>>());
    });

    test('nullable variants start null and accept values', () {
      final i = RxnInt();
      final s = RxnString();
      final b = RxnBool();
      final d = RxnDouble();
      final u = Rxn<User>();
      expect([
        i.value,
        s.value,
        b.value,
        d.value,
        u.value,
      ], everyElement(isNull));
      i.value = 1;
      s.value = 'x';
      b.value = true;
      d.value = 0.5;
      u.value = User('y');
      expect(i.value, 1);
      expect(s.value, 'x');
      expect(b.value, isTrue);
      expect(d.value, 0.5);
      expect(u.value!.name, 'y');
      i.value = null;
      expect(i.value, isNull);
    });

    test('Rx<T> and RxList/RxMap/RxSet constructors', () {
      expect(Rx<int>(3).value, 3);
      expect(RxList<int>().isEmpty, isTrue);
      expect(RxList<int>.filled(2, 7).toList(), [7, 7]);
      expect(RxList<int>.generate(3, (i) => i).toList(), [0, 1, 2]);
      expect(RxList<int>.of([1, 2]).length, 2);
      expect(RxMap<String, int>().isEmpty, isTrue);
      expect(RxSet<int>().isEmpty, isTrue);
    });
  });

  group('value, call and notifications', () {
    test('value get/set notifies only on change', () {
      final rx = 0.obs;
      final n = countNotifications(rx);
      rx.value = 1;
      rx.value = 1;
      rx.value = 2;
      expect(rx.value, 2);
      expect(n(), 2);
    });

    test('call(v) sets and returns, call() reads', () {
      final rx = 'a'.obs;
      expect(rx('b'), 'b');
      expect(rx(), 'b');
      expect(rx.value, 'b');
    });

    test('toString, string, toJson', () {
      expect(5.obs.toString(), '5');
      expect('hi'.obs.string, 'hi');
      expect(5.obs.toJson(), 5);
      expect(User('a', 2).obs.toJson(), {'name': 'a', 'age': 2});
    });

    test('equality compares with the held value', () {
      final rx = 3.obs;
      expect(rx == 3.obs, isTrue);
      // Rx == T compares with the held value by design.
      // ignore: unrelated_type_equality_checks
      expect(rx == 3, isTrue);
    });

    test('update() mutates a model and notifies', () {
      final user = User('a').obs;
      final n = countNotifications(user);
      user.update((u) => u!..name = 'b');
      expect(user.value.name, 'b');
      expect(n(), greaterThanOrEqualTo(1));
    });

    test('writes after close are ignored', () {
      final rx = 0.obs..close();
      rx.value = 5;
      expect(rx.isDisposed, isTrue);
    });
  });

  group('numbers', () {
    test('RxInt arithmetic and comparison', () {
      final c = 10.obs;
      c.value++;
      expect(c.value, 11);
      c.value += 4;
      expect(c.value, 15);
      expect(c > 10, isTrue);
      expect(c < 10, isFalse);
      expect(c >= 15, isTrue);
      expect(c <= 14, isFalse);
      expect(c * 2, 30);
      expect(c ~/ 2, 7);
      expect(c % 4, 3);
      expect(c.isOdd, isTrue);
      expect(c.abs(), 15);
      final plus = c + 5; // extension operator mutates and returns the Rx
      expect(plus.value, 20);
      expect(c.value, 20);
    });

    test('RxDouble', () {
      final d = 1.5.obs;
      d.value *= 2;
      expect(d.value, 3.0);
      expect(d.round(), 3);
      expect(d.toStringAsFixed(1), '3.0');
      expect(d > 2, isTrue);
    });

    test('RxnInt operators handle null', () {
      final n = RxnInt();
      expect(n > 1, isNull);
      n.value = 2;
      expect(n > 1, isTrue);
    });
  });

  group('bool and String', () {
    test('RxBool toggle, isTrue, isFalse, operators', () {
      final b = false.obs;
      final n = countNotifications(b);
      b.toggle();
      expect(b.value, isTrue);
      expect(b.isTrue, isTrue);
      expect(b.isFalse, isFalse);
      expect(b & false, isFalse);
      expect(b | false, isTrue);
      expect(n(), 1);
    });

    test('RxnBool toggle keeps null', () {
      final b = RxnBool();
      b.toggle();
      expect(b.value, isNull);
      b.value = true;
      b.toggle();
      expect(b.value, isFalse);
    });

    test('RxString behaves like a String', () {
      final s = 'hello'.obs;
      expect(s.value.length, 5);
      expect(s.contains('ell'), isTrue);
      expect(s.toUpperCase(), 'HELLO');
      expect(s.isNotEmpty, isTrue);
      expect(s.startsWith('he'), isTrue);
      expect(s.split('l'), ['he', '', 'o']);
      s.value += ' world';
      expect(s.value, 'hello world');
      expect(s + '!', 'hello world!');
    });
  });

  group('collections', () {
    test('RxList mutations notify', () {
      final list = <int>[].obs;
      final n = countNotifications(list);
      list.add(1);
      list.addAll([2, 3]);
      list.insert(0, 0);
      list[0] = 10;
      list.remove(2);
      list.removeWhere((e) => e == 3);
      list.sort();
      expect(list.toList(), [1, 10]);
      list.addIf(true, 5);
      list.addIf(false, 6);
      list.addAllIf(true, [7]);
      list.addNonNull(8);
      expect(list.toList(), [1, 10, 5, 7, 8]);
      list.assign(42);
      expect(list.toList(), [42]);
      list.assignAll([1, 2]);
      expect(list.toList(), [1, 2]);
      list.clear();
      expect(list.isEmpty, isTrue);
      expect(n(), greaterThanOrEqualTo(12));
    });

    test('RxList reads behave like a List', () {
      final list = [3, 1, 2].obs;
      expect(list.length, 3);
      expect(list.first, 3);
      expect(list.where((e) => e > 1).toList(), [3, 2]);
      expect(list.map((e) => e * 2).toList(), [6, 2, 4]);
      expect(list.contains(2), isTrue);
      expect([for (final e in list) e], [3, 1, 2]);
      final plus = list + [4];
      expect(plus.length, 4);
    });

    test('RxMap mutations notify', () {
      final map = <String, int>{}.obs;
      final n = countNotifications(map);
      map['a'] = 1;
      map.addAll({'b': 2});
      map.remove('a');
      expect(map.keys.toList(), ['b']);
      expect(map['b'], 2);
      map.assign('c', 3);
      expect(map.length, 1);
      map.assignAll({'x': 1, 'y': 2});
      expect(map.length, 2);
      map.clear();
      expect(map.isEmpty, isTrue);
      expect(n(), greaterThanOrEqualTo(6));
    });

    test('RxSet mutations notify', () {
      final set = <int>{}.obs;
      final n = countNotifications(set);
      set.add(1);
      set.add(1); // no change
      set.addAll({2, 3});
      set.remove(2);
      expect(set.contains(3), isTrue);
      expect(set.toSet(), {1, 3});
      set.assignAll([9]);
      expect(set.toSet(), {9});
      set.clear();
      expect(set.isEmpty, isTrue);
      expect(n(), greaterThanOrEqualTo(5));
    });
  });

  group('streams', () {
    test('listen receives changes', () async {
      final rx = 0.obs;
      final seen = <int>[];
      final sub = rx.listen(seen.add);
      rx.value = 1;
      rx.value = 2;
      await flush();
      expect(seen, [1, 2]);
      await sub.cancel();
    });

    test('stream supports map and multiple listeners', () async {
      final rx = 1.obs;
      final a = <int>[];
      final b = <String>[];
      final s1 = rx.stream.listen(a.add);
      final s2 = rx.stream.map((v) => 'v$v').listen(b.add);
      rx.value = 2;
      await flush();
      expect(a, [2]);
      expect(b, ['v2']);
      await s1.cancel();
      await s2.cancel();
    });

    test('listenAndPump primes with the current value', () async {
      final rx = 5.obs;
      final seen = <int>[];
      final sub = rx.listenAndPump(seen.add);
      await flush();
      rx.value = 6;
      await flush();
      expect(seen, [5, 6]);
      await sub.cancel();
    });

    test('bindStream copies stream events into the value', () async {
      final rx = 0.obs;
      final source = StreamController<int>();
      rx.bindStream(source.stream);
      source.add(3);
      await flush();
      expect(rx.value, 3);
      await source.close();
    });

    test('addError reaches stream listeners', () async {
      final rx = 0.obs;
      Object? error;
      final sub = rx.listen((_) {}, onError: (Object e) => error = e);
      rx.addError('boom');
      await flush();
      expect(error, 'boom');
      await sub.cancel();
    });

    test('close completes the stream', () async {
      final rx = 0.obs;
      var done = false;
      rx.listen((_) {}, onDone: () => done = true);
      rx.close();
      await flush();
      expect(done, isTrue);
    });
  });

  group('workers (1.0.0 style, awaiting after writes)', () {
    test('ever', () async {
      final count = 0.obs;
      var calls = 0;
      ever<int>(count, (_) => calls++);
      count.value = 1;
      await flush();
      count.value = 2;
      await flush();
      count.value = 2;
      await flush();
      expect(calls, 2);
    });

    test('ever with a bool and a function condition', () async {
      final count = 0.obs;
      final a = <int>[];
      final b = <int>[];
      ever<int>(count, a.add, condition: false);
      ever<int>(count, b.add, condition: () => count.value > 1);
      count.value = 1;
      count.value = 2;
      await flush();
      expect(a, isEmpty);
      // The condition is evaluated when each change is delivered (a microtask
      // after the writes), by which time count is 2 for both.
      expect(b, [1, 2]);
    });

    test('once', () async {
      final count = 0.obs;
      var calls = 0;
      final w = once<int>(count, (_) => calls++);
      count.value = 1;
      await flush();
      count.value = 2;
      await flush();
      expect(calls, 1);
      expect(w.disposed, isTrue);
    });

    test('everAll', () async {
      final a = 0.obs;
      final b = 'x'.obs;
      final seen = <Object?>[];
      final w = everAll([a, b], seen.add);
      a.value = 1;
      await flush();
      b.value = 'y';
      await flush();
      w.dispose();
      a.value = 2;
      await flush();
      expect(seen, [1, 'y']);
    });

    test('Worker.dispose and call() stop it; Workers disposes all', () async {
      final rx = 0.obs;
      var a = 0;
      var b = 0;
      final w1 = ever<int>(rx, (_) => a++);
      final w2 = ever<int>(rx, (_) => b++);
      rx.value = 1;
      await flush();
      w1();
      Workers([w2]).dispose();
      rx.value = 2;
      await flush();
      expect([a, b], [1, 1]);
      expect(w1.disposed && w2.disposed, isTrue);
    });

    test('ever on an RxList fires per mutation', () async {
      final list = <int>[].obs;
      var calls = 0;
      ever<List<int>>(list, (_) => calls++);
      list.add(1);
      await flush();
      list.addAll([2, 3]);
      await flush();
      list.remove(1);
      await flush();
      expect(calls, 3);
    });
  });
}
