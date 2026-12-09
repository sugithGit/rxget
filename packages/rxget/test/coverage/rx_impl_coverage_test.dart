import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class _Person {
  _Person(this.name);
  String name;

  Map<String, Object?> toJson() => {'name': name};
}

class _NoJson {
  @override
  String toString() => 'NoJson';
}

int Function() countNotifications(GetListenable<Object?> rx) {
  var count = 0;
  rx.addListener(() => count++);
  return () => count;
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('RxObjectMixin', () {
    test('call() reads, call(v) writes and notifies on change', () {
      final rx = Rx<int>(1);
      final count = countNotifications(rx);
      expect(rx(), 1);
      expect(rx(null), 1);
      expect(count(), 0);
      expect(rx(2), 2);
      expect(rx.value, 2);
      expect(count(), 1);
      expect(rx(2), 2);
      expect(count(), 1, reason: 'same value does not notify');
    });

    test('string and toString reflect the value', () {
      final rx = Rx<int>(42);
      expect(rx.string, '42');
      expect(rx.toString(), '42');
      expect('$rx', '42');
    });

    test('default mixin toJson returns the raw value (collections)', () {
      final list = RxList<int>(<int>[1, 2]);
      expect(identical(list.toJson(), list.value), isTrue);
      expect(jsonEncode(list), '[1,2]');
      final map = RxMap<String, int>(<String, int>{'a': 1});
      expect(jsonEncode(map), '{"a":1}');
    });

    test('== compares against raw values and other Rx instances', () {
      final a = Rx<int>(1);
      final b = Rx<int>(1);
      final c = Rx<int>(2);
      // Comparing an Rx with a raw value is the behaviour under test.
      // ignore: unrelated_type_equality_checks
      expect(a == 1, isTrue);
      // Comparing an Rx with a raw value is the behaviour under test.
      // ignore: unrelated_type_equality_checks
      expect(a == 2, isFalse);
      expect(a == b, isTrue);
      expect(a == c, isFalse);
      // Comparing an Rx with a raw value is the behaviour under test.
      // ignore: unrelated_type_equality_checks
      expect(a == 'one', isFalse);
    });

    test('hashCode is the hashCode of the value', () {
      expect(Rx<String>('x').hashCode, 'x'.hashCode);
      expect(Rx<int>(7).hashCode, Rx<int>(7).hashCode);
    });

    test('listenAndPump primes the stream with the current value', () async {
      final rx = Rx<int>(5);
      final events = <int>[];
      final sub = rx.listenAndPump(events.add);
      await flush();
      expect(events, [5]);
      rx.value = 6;
      await flush();
      expect(events, [5, 6]);
      await sub.cancel();
    });

    test('bindStream forwards stream values and cancels on close', () async {
      final rx = Rx<int>(0);
      final count = countNotifications(rx);
      final controller = StreamController<int>();
      rx.bindStream(controller.stream);
      controller.add(3);
      await flush();
      expect(rx.value, 3);
      expect(count(), 1);
      expect(controller.hasListener, isTrue);
      rx.close();
      expect(controller.hasListener, isFalse);
      await controller.close();
    });
  });

  group('_rxToJson via Rx/Rxn.toJson', () {
    test('JSON-native values pass through', () {
      expect(Rx<int>(1).toJson(), 1);
      expect(Rx<double>(1.5).toJson(), 1.5);
      expect(Rx<String>('s').toJson(), 's');
      expect(Rx<bool>(true).toJson(), true);
      expect(Rx<List<int>>([1]).toJson(), [1]);
      expect(Rx<Map<String, int>>({'a': 1}).toJson(), {'a': 1});
      expect(Rxn<int>().toJson(), isNull);
      expect(Rxn<int>(4).toJson(), 4);
    });

    test('jsonEncode works for primitives and models', () {
      expect(jsonEncode(5.obs), '5');
      expect(jsonEncode('hi'.obs), '"hi"');
      expect(jsonEncode(true.obs), 'true');
      expect(jsonEncode(Rxn<String>()), 'null');
      expect(jsonEncode(_Person('Ann').obs), '{"name":"Ann"}');
      expect(jsonEncode(Rxn<_Person>(_Person('Bo'))), '{"name":"Bo"}');
    });

    test('values without toJson throw UnsupportedError', () {
      final rx = Rx<_NoJson>(_NoJson());
      expect(
        rx.toJson,
        throwsA(
          isA<UnsupportedError>().having(
            (e) => e.message,
            'message',
            contains('_NoJson cannot be converted to JSON'),
          ),
        ),
      );
      expect(() => Rxn<_NoJson>(_NoJson()).toJson(), throwsUnsupportedError);
    });
  });

  group('_RxImpl', () {
    test('addError is delivered to stream listeners', () async {
      final rx = Rx<int>(0);
      final errors = <Object>[];
      final sub = rx.listen((_) {}, onError: (Object e) => errors.add(e));
      rx.addError(StateError('boom'), StackTrace.current);
      await flush();
      expect(errors.single, isA<StateError>());
      await sub.cancel();
    });

    test('map transforms stream events', () async {
      final rx = Rx<int>(1);
      final mapped = <String>[];
      final sub = rx.map((v) => 'v$v').listen(mapped.add);
      rx.value = 2;
      await flush();
      expect(mapped, ['v2']);
      await sub.cancel();
    });

    test('update always notifies, even for in-place mutation', () {
      final person = _Person('A');
      final rx = Rx<_Person>(person);
      final count = countNotifications(rx);
      rx.update((p) => p!..name = 'B');
      expect(rx.value.name, 'B');
      expect(identical(rx.value, person), isTrue);
      expect(count(), 1);
    });

    test('update is ignored after close', () {
      final rx = Rx<int>(1)..close();
      var called = false;
      rx.update((v) {
        called = true;
        return 2;
      });
      expect(called, isFalse);
      expect(rx.untrackedValue, 1);
    });

    test('trigger notifies even when the value is unchanged', () {
      final rx = Rx<int>(2);
      final count = countNotifications(rx);
      rx.trigger(2);
      expect(count(), 1);
      rx.trigger(3);
      expect(rx.value, 3);
      expect(count(), 2);
    });

    test('trigger is ignored after close', () {
      final rx = Rx<int>(2)
        ..close()
        ..trigger(5);
      expect(rx.untrackedValue, 2);
    });
  });

  group('RxBool / RxnBool', () {
    test('toString', () {
      expect(RxBool(true).toString(), 'true');
      expect(RxBool(false).toString(), 'false');
      expect(RxnBool().toString(), 'null');
      expect(RxnBool(true).toString(), 'true');
    });

    test('RxBoolExt operators, getters and toggle', () {
      final flag = RxBool(true);
      expect(flag.isTrue, isTrue);
      expect(flag.isFalse, isFalse);
      expect(flag & true, isTrue);
      expect(flag & false, isFalse);
      expect(flag | false, isTrue);
      expect(flag ^ true, isFalse);
      expect(flag ^ false, isTrue);

      final count = countNotifications(flag);
      flag.toggle();
      expect(flag.value, isFalse);
      expect(count(), 1);
      expect(flag | false, isFalse);
      expect(flag | true, isTrue);
      flag.toggle();
      expect(flag.value, isTrue);
      expect(count(), 2);
    });

    test('RxnBoolExt with a value', () {
      final flag = RxnBool(true);
      expect(flag.isTrue, isTrue);
      expect(flag.isFalse, isFalse);
      expect(flag & true, isTrue);
      expect(flag & false, isFalse);
      expect(flag | false, isTrue);
      expect(flag ^ true, isFalse);
      expect(flag ^ false, isTrue);
      final count = countNotifications(flag);
      flag.toggle();
      expect(flag.value, isFalse);
      expect(count(), 1);
    });

    test('RxnBoolExt with null', () {
      final flag = RxnBool();
      expect(flag.isTrue, isNull);
      expect(flag.isFalse, isNull);
      expect(flag & true, isNull);
      expect(flag | true, isNull);
      expect(flag ^ true, isFalse);
      final count = countNotifications(flag);
      flag.toggle();
      expect(flag.value, isNull);
      expect(count(), 0);
    });
  });

  group('.obs extensions', () {
    test('primitive extensions create typed Rx wrappers', () {
      final s = 'a'.obs;
      final i = 1.obs;
      final d = 1.5.obs;
      final b = false.obs;
      expect(s, isA<RxString>());
      expect(s.value, 'a');
      expect(i, isA<RxInt>());
      expect(i.value, 1);
      expect(d, isA<RxDouble>());
      expect(d.value, 1.5);
      expect(b, isA<RxBool>());
      expect(b.value, isFalse);
    });

    test('RxT wraps any object', () {
      final person = _Person('Z');
      final rx = person.obs;
      expect(rx, isA<Rx<_Person>>());
      expect(identical(rx.value, person), isTrue);
    });

    test('RxTnew.obs<T>() uses the requested type', () {
      const Object value = 3;
      final rx = RxTnew(value).obs<num>();
      expect(rx, isA<Rx<num>>());
      expect(rx.value, 3);
      expect(() => RxTnew(value).obs<String>(), throwsA(isA<TypeError>()));
    });

    test('Rxn starts null and accepts values', () {
      final rx = Rxn<int>();
      final count = countNotifications(rx);
      expect(rx.value, isNull);
      rx.value = 9;
      expect(rx.value, 9);
      expect(count(), 1);
    });
  });
}
