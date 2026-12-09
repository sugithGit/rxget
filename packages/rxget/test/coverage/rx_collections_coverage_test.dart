import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

/// Attaches a listener to [rx] and returns a getter for the notification
/// count.
int Function() countNotifications(GetListenable<Object?> rx) {
  var count = 0;
  rx.addListener(() => count++);
  return () => count;
}

void main() {
  group('RxSet', () {
    test('default constructor holds an empty set', () {
      final set = RxSet<int>();
      expect(set.length, 0);
      expect(set.isEmpty, isTrue);
    });

    test('operator + adds all elements, notifies once, returns itself', () {
      final set = RxSet<int>(<int>{1});
      final count = countNotifications(set);
      final result = set + {2, 3};
      expect(identical(result, set), isTrue);
      expect(set.toSet(), {1, 2, 3});
      expect(count(), 1);
    });

    test('update runs the callback with the value and notifies', () {
      final set = RxSet<int>(<int>{1});
      final count = countNotifications(set);
      Iterable<int>? seen;
      set.update((value) {
        seen = value;
        (value! as Set<int>).add(5);
      });
      expect(seen, same(set.value));
      expect(set.contains(5), isTrue);
      expect(count(), 1);
    });

    test('add notifies only when the element was new', () {
      final set = RxSet<String>(<String>{});
      final count = countNotifications(set);
      expect(set.add('a'), isTrue);
      expect(count(), 1);
      expect(set.add('a'), isFalse);
      expect(count(), 1);
      expect(set.length, 1);
    });

    test('contains, iterator, length, lookup and toSet read the value', () {
      final set = RxSet<String>(<String>{'x', 'y'});
      expect(set.contains('x'), isTrue);
      expect(set.contains('z'), isFalse);
      final it = set.iterator;
      final collected = <String>[];
      while (it.moveNext()) {
        collected.add(it.current);
      }
      expect(collected, ['x', 'y']);
      expect(set.length, 2);
      expect(set.lookup('y'), 'y');
      expect(set.lookup('q'), isNull);
      final copy = set.toSet();
      expect(copy, {'x', 'y'});
      copy.add('z');
      expect(set.contains('z'), isFalse, reason: 'toSet returns a copy');
    });

    test('remove notifies only when something was removed', () {
      final set = RxSet<int>(<int>{1, 2});
      final count = countNotifications(set);
      expect(set.remove(1), isTrue);
      expect(count(), 1);
      expect(set.remove(42), isFalse);
      expect(count(), 1);
      expect(set.toSet(), {2});
    });

    test('addAll, clear, removeAll, retainAll, retainWhere each notify', () {
      final set = RxSet<int>(<int>{});
      final count = countNotifications(set);

      set.addAll([1, 2, 3, 4, 5, 6]);
      expect(set.toSet(), {1, 2, 3, 4, 5, 6});
      expect(count(), 1);

      set.removeAll([1, 2]);
      expect(set.toSet(), {3, 4, 5, 6});
      expect(count(), 2);

      set.retainAll([3, 4, 5]);
      expect(set.toSet(), {3, 4, 5});
      expect(count(), 3);

      set.retainWhere((e) => e.isOdd);
      expect(set.toSet(), {3, 5});
      expect(count(), 4);

      set.clear();
      expect(set.isEmpty, isTrue);
      expect(count(), 5);
    });

    test('.obs copies the set into a new RxSet', () {
      final source = {1, 2};
      final rx = source.obs;
      expect(rx, isA<RxSet<int>>());
      expect(rx.toSet(), {1, 2});
      rx.add(3);
      expect(source, {1, 2}, reason: 'the source set is not shared');
    });

    test('addIf respects bool and Condition conditions', () {
      final set = <int>{}
        ..addIf(true, 1)
        ..addIf(false, 2)
        ..addIf(() => true, 3)
        ..addIf(() => false, 4)
        ..addIf('not a bool', 5)
        ..addIf(null, 6);
      expect(set, {1, 3});
    });

    test('addAllIf respects bool and Condition conditions', () {
      final set = <int>{}
        ..addAllIf(true, [1, 2])
        ..addAllIf(false, [3])
        ..addAllIf(() => true, [4])
        ..addAllIf(() => false, [5])
        ..addAllIf(7, [6]);
      expect(set, {1, 2, 4});
    });

    test('assign and assignAll replace contents of an RxSet', () {
      final rx = RxSet<int>(<int>{1, 2});
      final count = countNotifications(rx);
      rx.assign(9);
      expect(rx.toSet(), {9});
      expect(count(), 2, reason: 'clear + add');

      rx.assignAll([7, 8]);
      expect(rx.toSet(), {7, 8});
      expect(count(), 4, reason: 'clear + addAll');
    });

    test('assign and assignAll work on a plain set', () {
      final set = {1, 2}..assign(3);
      expect(set, {3});
      set.assignAll([4, 5]);
      expect(set, {4, 5});
    });
  });

  group('RxMap', () {
    test('default constructor holds an empty map', () {
      final map = RxMap<String, int>();
      expect(map.isEmpty, isTrue);
      expect(map.keys, isEmpty);
    });

    test('factories copy or wrap the source map', () {
      final source = {'a': 1};

      final from = RxMap<String, int>.from(source);
      from['b'] = 2;
      expect(from.value, {'a': 1, 'b': 2});
      expect(source, {'a': 1});

      final of = RxMap<String, int>.of(source);
      of['c'] = 3;
      expect(of.value, {'a': 1, 'c': 3});
      expect(source, {'a': 1});

      final unmodifiable = RxMap<String, int>.unmodifiable(source);
      expect(unmodifiable['a'], 1);
      expect(() => unmodifiable['z'] = 0, throwsUnsupportedError);

      final identity = RxMap<String, int>.identity();
      const key = 'k';
      identity[key] = 5;
      expect(identity[key], 5);
      expect(identity.length, 1);
    });

    test('[] reads, []= writes and notifies', () {
      final map = RxMap<String, int>(<String, int>{});
      final count = countNotifications(map);
      map['a'] = 1;
      expect(map['a'], 1);
      expect(map['missing'], isNull);
      expect(count(), 1);
      map['a'] = 2;
      expect(map['a'], 2);
      expect(count(), 2);
    });

    test('keys, remove and clear', () {
      final map = RxMap<String, int>(<String, int>{'a': 1, 'b': 2});
      final count = countNotifications(map);
      expect(map.keys, ['a', 'b']);

      expect(map.remove('a'), 1);
      expect(map.value, {'b': 2});
      expect(count(), 1);

      expect(map.remove('nope'), isNull);
      expect(count(), 2, reason: 'remove always refreshes');

      map.clear();
      expect(map.isEmpty, isTrue);
      expect(count(), 3);
    });

    test('.obs wraps the same map instance', () {
      final source = <String, int>{'a': 1};
      final rx = source.obs;
      expect(rx, isA<RxMap<String, int>>());
      expect(identical(rx.value, source), isTrue);
    });

    test('addIf respects bool and Condition conditions', () {
      final map = <String, int>{}
        ..addIf(true, 'a', 1)
        ..addIf(false, 'b', 2)
        ..addIf(() => true, 'c', 3)
        ..addIf(() => false, 'd', 4)
        ..addIf('x', 'e', 5);
      expect(map, {'a': 1, 'c': 3});
    });

    test('addAllIf respects bool and Condition conditions', () {
      final map = <String, int>{}
        ..addAllIf(true, {'a': 1})
        ..addAllIf(false, {'b': 2})
        ..addAllIf(() => true, {'c': 3})
        ..addAllIf(() => false, {'d': 4})
        ..addAllIf(null, {'e': 5});
      expect(map, {'a': 1, 'c': 3});
    });

    test('assign on an RxMap replaces contents and notifies once', () {
      final rx = RxMap<String, int>(<String, int>{'a': 1, 'b': 2});
      final count = countNotifications(rx);
      rx.assign('z', 26);
      expect(rx.value, {'z': 26});
      expect(count(), 1, reason: 'value.clear() does not notify, []= does');
    });

    test('assign on a plain map replaces contents', () {
      final map = <String, int>{'a': 1}..assign('b', 2);
      expect(map, {'b': 2});
    });

    test('assignAll with an RxMap sharing the same value is a no-op', () {
      final inner = <String, int>{'a': 1};
      final rx = RxMap<String, int>(inner);
      final other = RxMap<String, int>(inner);
      final count = countNotifications(rx);
      rx.assignAll(other);
      expect(count(), 0);
      expect(identical(rx.value, inner), isTrue);
    });

    test('assignAll with the identical plain map is a no-op', () {
      final inner = <String, int>{'a': 1};
      final rx = RxMap<String, int>(inner);
      final count = countNotifications(rx);
      rx.assignAll(inner);
      expect(count(), 0);
    });

    test('assignAll with a different RxMap value replaces and notifies', () {
      final rx = RxMap<String, int>(<String, int>{'a': 1});
      final other = RxMap<String, int>(<String, int>{'b': 2});
      final count = countNotifications(rx);
      rx.assignAll(other);
      expect(rx.value, {'b': 2});
      expect(identical(rx.value, other), isTrue);
      // One notification for one replacement.
      expect(count(), 1);
    });

    test('assignAll with a new plain map replaces and notifies', () {
      final rx = RxMap<String, int>(<String, int>{'a': 1});
      final replacement = <String, int>{'c': 3};
      final count = countNotifications(rx);
      rx.assignAll(replacement);
      expect(identical(rx.value, replacement), isTrue);
      expect(count(), 1);
    });

    test('assignAll on a plain map', () {
      final map = <String, int>{'a': 1};
      map.assignAll(map);
      expect(map, {'a': 1}, reason: 'identical map is left alone');
      map.assignAll({'x': 9});
      expect(map, {'x': 9});
    });
  });

  group('RxList', () {
    test('default constructor holds an empty list', () {
      final list = RxList<int>();
      expect(list.isEmpty, isTrue);
    });

    test('factories', () {
      final filled = RxList<int>.filled(3, 7);
      expect(filled.value, [7, 7, 7]);
      expect(() => filled.add(1), throwsUnsupportedError);

      final filledGrowable = RxList<int>.filled(1, 0, growable: true)..add(1);
      expect(filledGrowable.value, [0, 1]);

      final empty = RxList<int>.empty();
      expect(empty.isEmpty, isTrue);
      expect(() => empty.add(1), throwsUnsupportedError);
      final emptyGrowable = RxList<int>.empty(growable: true)..add(1);
      expect(emptyGrowable.value, [1]);

      final source = [1, 2];
      final from = RxList<int>.from(source)..add(3);
      expect(from.value, [1, 2, 3]);
      expect(source, [1, 2]);

      final of = RxList<int>.of(source)..add(4);
      expect(of.value, [1, 2, 4]);
      expect(source, [1, 2]);

      final generated = RxList<int>.generate(4, (i) => i * i);
      expect(generated.value, [0, 1, 4, 9]);

      final unmodifiable = RxList<int>.unmodifiable(source);
      expect(unmodifiable.value, [1, 2]);
      expect(() => unmodifiable[0] = 5, throwsUnsupportedError);
    });

    test('iterator, [] and []=', () {
      final list = RxList<String>(<String>['a', 'b']);
      final count = countNotifications(list);
      final it = list.iterator;
      final seen = <String>[];
      while (it.moveNext()) {
        seen.add(it.current);
      }
      expect(seen, ['a', 'b']);
      expect(list[1], 'b');
      list[0] = 'z';
      expect(list.value, ['z', 'b']);
      expect(count(), 1);
    });

    test('operator + adds elements, notifies once, returns itself', () {
      final list = RxList<int>(<int>[1]);
      final count = countNotifications(list);
      final result = list + [2, 3];
      expect(identical(result, list), isTrue);
      expect(list.value, [1, 2, 3]);
      expect(count(), 1);
    });

    test('add, addAll, insertAll and sort notify', () {
      final list = RxList<int>(<int>[]);
      final count = countNotifications(list);
      list.add(3);
      expect(count(), 1);
      list.addAll([1, 2]);
      expect(list.value, [3, 1, 2]);
      expect(count(), 2);
      list.insertAll(1, [9, 8]);
      expect(list.value, [3, 9, 8, 1, 2]);
      expect(count(), 3);
      list.sort();
      expect(list.value, [1, 2, 3, 8, 9]);
      expect(count(), 4);
      list.sort((a, b) => b.compareTo(a));
      expect(list.value, [9, 8, 3, 2, 1]);
      expect(count(), 5);
    });

    test('remove, removeWhere and retainWhere notify', () {
      final list = RxList<int>(<int>[1, 2, 3, 4, 5, 6]);
      final count = countNotifications(list);
      expect(list.remove(1), isTrue);
      expect(count(), 1);
      expect(list.remove(100), isFalse);
      expect(count(), 2, reason: 'remove always refreshes');
      list.removeWhere((e) => e == 2);
      expect(list.value, [3, 4, 5, 6]);
      expect(count(), 3);
      list.retainWhere((e) => e.isEven);
      expect(list.value, [4, 6]);
      expect(count(), 4);
    });

    test('length getter and setter', () {
      final list = RxList<int?>(<int?>[1, 2, 3]);
      final count = countNotifications(list);
      expect(list.length, 3);
      list.length = 1;
      expect(list.value, [1]);
      expect(count(), 1);
      list.length = 3;
      expect(list.value, [1, null, null]);
      expect(count(), 2);
    });

    test('reversed, where and whereType read without notifying', () {
      final list = RxList<Object>(<Object>[1, 'a', 2, 'b']);
      final count = countNotifications(list);
      expect(list.reversed.toList(), ['b', 2, 'a', 1]);
      expect(list.where((e) => e is int && e > 1).toList(), [2]);
      expect(list.whereType<String>().toList(), ['a', 'b']);
      expect(count(), 0);
    });

    test('.obs wraps the same list instance', () {
      final source = <int>[1, 2];
      final rx = source.obs;
      expect(rx, isA<RxList<int>>());
      expect(identical(rx.value, source), isTrue);
    });

    test('addNonNull skips null', () {
      final list = <int?>[]
        ..addNonNull(1)
        ..addNonNull(null);
      expect(list, [1]);
    });

    test('addIf and addAllIf respect bool and Condition conditions', () {
      final list = <int>[]
        ..addIf(true, 1)
        ..addIf(false, 2)
        ..addIf(() => true, 3)
        ..addIf(() => false, 4)
        ..addIf('no', 5)
        ..addAllIf(true, [6, 7])
        ..addAllIf(false, [8])
        ..addAllIf(() => true, [9])
        ..addAllIf(() => false, [10])
        ..addAllIf(null, [11]);
      expect(list, [1, 3, 6, 7, 9]);
    });

    test('assign and assignAll on an RxList notify once each', () {
      final rx = RxList<int>(<int>[1, 2, 3]);
      final count = countNotifications(rx);
      rx.assign(5);
      expect(rx.value, [5]);
      expect(count(), 1);
      rx.assignAll([6, 7]);
      expect(rx.value, [6, 7]);
      expect(count(), 2);
    });

    test('assign and assignAll on a plain list replace its contents', () {
      final list = <int>[1]..assign(2);
      expect(list, [2]);
      list.assignAll([3, 4]);
      expect(list, [3, 4]);
    });
  });
}
