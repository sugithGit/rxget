import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

/// Collects every value emitted by [rx] so tests can assert that mutating
/// operators notify listeners.
List<T> _record<T>(Rx<T> rx) {
  final events = <T>[];
  rx.listen(events.add);
  return events;
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('RxNumExt (non-nullable num)', () {
    test('arithmetic operators forward to the value', () {
      final Rx<num> rx = Rx<num>(7);
      const num n = 7;
      expect(RxNumExt(rx) * 3, n * 3);
      expect(RxNumExt(rx) % 4, n % 4);
      expect(RxNumExt(Rx<num>(-7)) % 4, 1);
      expect(RxNumExt(rx) / 2, n / 2);
      expect(RxNumExt(rx) ~/ 2, n ~/ 2);
      expect(-RxNumExt(rx), -n);
      expect(RxNumExt(Rx<num>(-7)).remainder(4), (-7).remainder(4));
    });

    test('relational operators forward to the value', () {
      final Rx<num> rx = Rx<num>(5);
      expect(RxNumExt(rx) < 6, isTrue);
      expect(RxNumExt(rx) < 5, isFalse);
      expect(RxNumExt(rx) <= 5, isTrue);
      expect(RxNumExt(rx) <= 4, isFalse);
      expect(RxNumExt(rx) > 4, isTrue);
      expect(RxNumExt(rx) > 5, isFalse);
      expect(RxNumExt(rx) >= 5, isTrue);
      expect(RxNumExt(rx) >= 6, isFalse);
    });

    test('predicates forward to the value', () {
      expect(RxNumExt(Rx<num>(double.nan)).isNaN, isTrue);
      expect(RxNumExt(Rx<num>(1)).isNaN, isFalse);
      expect(RxNumExt(Rx<num>(-1)).isNegative, isTrue);
      expect(RxNumExt(Rx<num>(-0.0)).isNegative, isTrue);
      expect(RxNumExt(Rx<num>(1)).isNegative, isFalse);
      expect(RxNumExt(Rx<num>(double.infinity)).isInfinite, isTrue);
      expect(RxNumExt(Rx<num>(1)).isInfinite, isFalse);
      expect(RxNumExt(Rx<num>(1)).isFinite, isTrue);
      expect(RxNumExt(Rx<num>(double.negativeInfinity)).isFinite, isFalse);
    });

    test('rounding and conversion forward to the value', () {
      final Rx<num> rx = Rx<num>(-3.5);
      const num n = -3.5;
      expect(RxNumExt(rx).abs(), n.abs());
      expect(RxNumExt(rx).sign, n.sign);
      expect(RxNumExt(rx).round(), n.round());
      expect(RxNumExt(rx).floor(), n.floor());
      expect(RxNumExt(rx).ceil(), n.ceil());
      expect(RxNumExt(rx).truncate(), n.truncate());
      expect(RxNumExt(rx).roundToDouble(), n.roundToDouble());
      expect(RxNumExt(rx).floorToDouble(), n.floorToDouble());
      expect(RxNumExt(rx).ceilToDouble(), n.ceilToDouble());
      expect(RxNumExt(rx).truncateToDouble(), n.truncateToDouble());
      expect(RxNumExt(rx).clamp(-2, 2), -2);
      expect(RxNumExt(Rx<num>(1)).clamp(-2, 2), 1);
      expect(RxNumExt(rx).toInt(), n.toInt());
      expect(RxNumExt(Rx<num>(3)).toDouble(), 3.0);
      expect(RxNumExt(Rx<num>(3)).toDouble(), isA<double>());
    });

    test('string conversions forward to the value', () {
      final Rx<num> rx = Rx<num>(4321.12345678);
      expect(RxNumExt(rx).toStringAsFixed(3), '4321.123');
      expect(RxNumExt(Rx<num>(123456)).toStringAsExponential(), '1.23456e+5');
      expect(RxNumExt(Rx<num>(123456)).toStringAsExponential(3), '1.235e+5');
      expect(RxNumExt(Rx<num>(1234567)).toStringAsPrecision(3), '1.23e+6');
    });

    test('operators read the current value after mutation', () {
      final Rx<num> rx = Rx<num>(2);
      expect(RxNumExt(rx) * 2, 4);
      rx.value = 10;
      expect(RxNumExt(rx) * 2, 20);
    });
  });

  group('RxnNumExt (nullable num)', () {
    test('operators forward when the value is non-null', () {
      final Rx<num?> rx = Rx<num?>(7);
      expect(RxnNumExt(rx) * 3, 21);
      expect(RxnNumExt(rx) % 4, 3);
      expect(RxnNumExt(rx) / 2, 3.5);
      expect(RxnNumExt(rx) ~/ 2, 3);
      expect(-RxnNumExt(rx), -7);
      expect(RxnNumExt(Rx<num?>(-7)).remainder(4), (-7).remainder(4));
      expect(RxnNumExt(rx) < 8, isTrue);
      expect(RxnNumExt(rx) < 7, isFalse);
      expect(RxnNumExt(rx) <= 7, isTrue);
      expect(RxnNumExt(rx) <= 6, isFalse);
      expect(RxnNumExt(rx) > 6, isTrue);
      expect(RxnNumExt(rx) > 7, isFalse);
      expect(RxnNumExt(rx) >= 7, isTrue);
      expect(RxnNumExt(rx) >= 8, isFalse);
    });

    test('operators return null when the value is null', () {
      final Rx<num?> rx = Rx<num?>(null);
      expect(RxnNumExt(rx) * 3, isNull);
      expect(RxnNumExt(rx) % 4, isNull);
      expect(RxnNumExt(rx) / 2, isNull);
      expect(RxnNumExt(rx) ~/ 2, isNull);
      expect(-RxnNumExt(rx), isNull);
      expect(RxnNumExt(rx).remainder(4), isNull);
      expect(RxnNumExt(rx) < 8, isNull);
      expect(RxnNumExt(rx) <= 7, isNull);
      expect(RxnNumExt(rx) > 6, isNull);
      expect(RxnNumExt(rx) >= 7, isNull);
    });

    test('getters and methods forward when non-null', () {
      final Rx<num?> rx = Rx<num?>(-3.5);
      const num n = -3.5;
      expect(RxnNumExt(Rx<num?>(double.nan)).isNaN, isTrue);
      expect(RxnNumExt(rx).isNaN, isFalse);
      expect(RxnNumExt(rx).isNegative, isTrue);
      expect(RxnNumExt(Rx<num?>(double.infinity)).isInfinite, isTrue);
      expect(RxnNumExt(rx).isInfinite, isFalse);
      expect(RxnNumExt(rx).isFinite, isTrue);
      expect(RxnNumExt(rx).abs(), n.abs());
      expect(RxnNumExt(rx).sign, n.sign);
      expect(RxnNumExt(rx).round(), n.round());
      expect(RxnNumExt(rx).floor(), n.floor());
      expect(RxnNumExt(rx).ceil(), n.ceil());
      expect(RxnNumExt(rx).truncate(), n.truncate());
      expect(RxnNumExt(rx).roundToDouble(), n.roundToDouble());
      expect(RxnNumExt(rx).floorToDouble(), n.floorToDouble());
      expect(RxnNumExt(rx).ceilToDouble(), n.ceilToDouble());
      expect(RxnNumExt(rx).truncateToDouble(), n.truncateToDouble());
      expect(RxnNumExt(rx).clamp(-2, 2), -2);
      expect(RxnNumExt(rx).toInt(), n.toInt());
      expect(RxnNumExt(Rx<num?>(3)).toDouble(), 3.0);
      expect(RxnNumExt(Rx<num?>(4321.12345678)).toStringAsFixed(3), '4321.123');
      expect(RxnNumExt(Rx<num?>(123456)).toStringAsExponential(), '1.23456e+5');
      expect(RxnNumExt(Rx<num?>(123456)).toStringAsExponential(3), '1.235e+5');
      expect(RxnNumExt(Rx<num?>(1234567)).toStringAsPrecision(3), '1.23e+6');
    });

    test('getters and methods return null when null', () {
      final Rx<num?> rx = Rx<num?>(null);
      expect(RxnNumExt(rx).isNaN, isNull);
      expect(RxnNumExt(rx).isNegative, isNull);
      expect(RxnNumExt(rx).isInfinite, isNull);
      expect(RxnNumExt(rx).isFinite, isNull);
      expect(RxnNumExt(rx).abs(), isNull);
      expect(RxnNumExt(rx).sign, isNull);
      expect(RxnNumExt(rx).round(), isNull);
      expect(RxnNumExt(rx).floor(), isNull);
      expect(RxnNumExt(rx).ceil(), isNull);
      expect(RxnNumExt(rx).truncate(), isNull);
      expect(RxnNumExt(rx).roundToDouble(), isNull);
      expect(RxnNumExt(rx).floorToDouble(), isNull);
      expect(RxnNumExt(rx).ceilToDouble(), isNull);
      expect(RxnNumExt(rx).truncateToDouble(), isNull);
      expect(RxnNumExt(rx).clamp(-2, 2), isNull);
      expect(RxnNumExt(rx).toInt(), isNull);
      expect(RxnNumExt(rx).toDouble(), isNull);
      expect(RxnNumExt(rx).toStringAsFixed(3), isNull);
      expect(RxnNumExt(rx).toStringAsExponential(), isNull);
      expect(RxnNumExt(rx).toStringAsPrecision(3), isNull);
    });
  });

  group('RxNum', () {
    test('+ and - write the value, return it and notify listeners', () async {
      final rx = RxNum(10);
      final events = _record<num>(rx);

      expect(rx + 5, 15);
      expect(rx.value, 15);
      expect(rx - 2.5, 12.5);
      expect(rx.value, 12.5);

      await _flush();
      expect(events, [15, 12.5]);
    });
  });

  group('RxnNum', () {
    test('+ and - mutate and notify when non-null', () async {
      final rx = RxnNum(10);
      final events = _record<num?>(rx);

      expect(rx + 5, 15);
      expect(rx.value, 15);
      expect(rx - 3, 12);
      expect(rx.value, 12);

      await _flush();
      expect(events, [15, 12]);
    });

    test('+ and - return null and do not notify when null', () async {
      final rx = RxnNum();
      final events = _record<num?>(rx);

      expect(rx + 5, isNull);
      expect(rx - 5, isNull);
      expect(rx.value, isNull);

      await _flush();
      expect(events, isEmpty);
    });
  });

  group('RxDoubleExt (non-nullable double)', () {
    test('+ and - write the value, return this and notify', () async {
      final rx = RxDouble(1.5);
      final events = _record<double>(rx);

      final added = rx + 2;
      expect(identical(added, rx), isTrue);
      expect(rx.value, 3.5);
      final subtracted = rx - 1;
      expect(identical(subtracted, rx), isTrue);
      expect(rx.value, 2.5);

      await _flush();
      expect(events, [3.5, 2.5]);
    });

    test('operators and methods forward to the value', () {
      final rx = RxDouble(-7.5);
      const d = -7.5;
      expect(rx * 2, d * 2);
      expect(rx % 2, d % 2);
      expect(rx / 2, d / 2);
      expect(rx ~/ 2, d ~/ 2);
      expect(-rx, -d);
      expect(rx.abs(), d.abs());
      expect(rx.sign, d.sign);
      expect(rx.round(), d.round());
      expect(rx.floor(), d.floor());
      expect(rx.ceil(), d.ceil());
      expect(rx.truncate(), d.truncate());
      expect(rx.roundToDouble(), d.roundToDouble());
      expect(rx.floorToDouble(), d.floorToDouble());
      expect(rx.ceilToDouble(), d.ceilToDouble());
      expect(rx.truncateToDouble(), d.truncateToDouble());
    });

    test('.obs on a double creates an RxDouble', () {
      final rx = 2.5.obs;
      expect(rx, isA<RxDouble>());
      expect(rx.value, 2.5);
    });
  });

  group('RxnDoubleExt (nullable double)', () {
    test('+ writes the value, returns this and notifies', () async {
      final rx = RxnDouble(1.5);
      final events = _record<double?>(rx);

      final result = rx + 2;
      expect(identical(result, rx), isTrue);
      expect(rx.value, 3.5);

      await _flush();
      expect(events, [3.5]);
    });

    test('- subtracts, writes the value and returns this', () async {
      final rx = RxnDouble(10);
      final events = _record<double?>(rx);

      final result = rx - 2;
      expect(identical(result, rx), isTrue);
      expect(rx.value, 8.0);

      await _flush();
      expect(events, [8.0]);
    });

    test('+ and - return null and leave value null when null', () async {
      final rx = RxnDouble();
      final events = _record<double?>(rx);
      expect(rx + 2, isNull);
      expect(rx - 2, isNull);
      expect(rx.value, isNull);
      await _flush();
      expect(events, isEmpty);
    });

    test('operators and methods forward when non-null', () {
      final rx = RxnDouble(-7.5);
      const d = -7.5;
      expect(rx * 2, d * 2);
      expect(rx % 2, d % 2);
      expect(rx / 2, d / 2);
      expect(rx ~/ 2, d ~/ 2);
      expect(-rx, -d);
      expect(rx.abs(), d.abs());
      expect(rx.sign, d.sign);
      expect(rx.round(), d.round());
      expect(rx.floor(), d.floor());
      expect(rx.ceil(), d.ceil());
      expect(rx.truncate(), d.truncate());
      expect(rx.roundToDouble(), d.roundToDouble());
      expect(rx.floorToDouble(), d.floorToDouble());
      expect(rx.ceilToDouble(), d.ceilToDouble());
      expect(rx.truncateToDouble(), d.truncateToDouble());
    });

    test('operators and methods return null when null', () {
      final rx = RxnDouble();
      expect(rx * 2, isNull);
      expect(rx % 2, isNull);
      expect(rx / 2, isNull);
      expect(rx ~/ 2, isNull);
      expect(-rx, isNull);
      expect(rx.abs(), isNull);
      expect(rx.sign, isNull);
      expect(rx.round(), isNull);
      expect(rx.floor(), isNull);
      expect(rx.ceil(), isNull);
      expect(rx.truncate(), isNull);
      expect(rx.roundToDouble(), isNull);
      expect(rx.floorToDouble(), isNull);
      expect(rx.ceilToDouble(), isNull);
      expect(rx.truncateToDouble(), isNull);
    });
  });

  group('RxInt', () {
    test('+ and - write the value, return this and notify', () async {
      final rx = RxInt(5);
      final events = _record<int>(rx);

      final added = rx + 3;
      expect(identical(added, rx), isTrue);
      expect(rx.value, 8);
      final subtracted = rx - 10;
      expect(identical(subtracted, rx), isTrue);
      expect(rx.value, -2);

      await _flush();
      expect(events, [8, -2]);
    });
  });

  group('RxnInt', () {
    test('+ and - mutate, return this and notify when non-null', () async {
      final rx = RxnInt(5);
      final events = _record<int?>(rx);

      expect(identical(rx + 3, rx), isTrue);
      expect(rx.value, 8);
      expect(identical(rx - 10, rx), isTrue);
      expect(rx.value, -2);

      await _flush();
      expect(events, [8, -2]);
    });

    test('+ and - return this unchanged when null', () async {
      final rx = RxnInt();
      final events = _record<int?>(rx);

      expect(identical(rx + 3, rx), isTrue);
      expect(identical(rx - 3, rx), isTrue);
      expect(rx.value, isNull);

      await _flush();
      expect(events, isEmpty);
    });
  });

  group('RxIntExt (non-nullable int)', () {
    test('bitwise operators forward to the value', () {
      final rx = RxInt(12); // 0b1100
      expect(rx & 10, 12 & 10);
      expect(rx | 3, 12 | 3);
      expect(rx ^ 5, 12 ^ 5);
      expect(~rx, ~12);
      expect(rx << 2, 48);
      expect(rx >> 2, 3);
    });

    test('integer math forwards to the value', () {
      final rx = RxInt(3);
      expect(rx.modPow(4, 5), 3.modPow(4, 5));
      expect(rx.modInverse(7), 3.modInverse(7));
      expect(RxInt(12).gcd(18), 6);
      expect(RxInt(4).isEven, isTrue);
      expect(rx.isEven, isFalse);
      expect(rx.isOdd, isTrue);
      expect(RxInt(4).isOdd, isFalse);
      expect(rx.bitLength, 2);
      expect(RxInt(-1).toUnsigned(5), 31);
      expect(RxInt(16).toSigned(5), -16);
    });

    test('sign, rounding and conversion forward to the value', () {
      final rx = RxInt(-9);
      expect(-rx, 9);
      expect(rx.abs(), 9);
      expect(rx.sign, -1);
      expect(rx.round(), -9);
      expect(rx.floor(), -9);
      expect(rx.ceil(), -9);
      expect(rx.truncate(), -9);
      expect(rx.roundToDouble(), -9.0);
      expect(rx.floorToDouble(), -9.0);
      expect(rx.ceilToDouble(), -9.0);
      expect(rx.truncateToDouble(), -9.0);
      expect(rx.truncateToDouble(), isA<double>());
    });
  });

  group('RxnIntExt (nullable int)', () {
    test('operators and methods forward when non-null', () {
      final rx = RxnInt(12);
      expect(rx & 10, 12 & 10);
      expect(rx | 3, 12 | 3);
      expect(rx ^ 5, 12 ^ 5);
      expect(~rx, ~12);
      expect(rx << 2, 48);
      expect(rx >> 2, 3);
      expect(RxnInt(3).modPow(4, 5), 3.modPow(4, 5));
      expect(RxnInt(3).modInverse(7), 3.modInverse(7));
      expect(rx.gcd(18), 6);
      expect(rx.isEven, isTrue);
      expect(rx.isOdd, isFalse);
      expect(rx.bitLength, 4);
      expect(RxnInt(-1).toUnsigned(5), 31);
      expect(RxnInt(16).toSigned(5), -16);
      expect(-rx, -12);
      expect(RxnInt(-12).abs(), 12);
      expect(RxnInt(-12).sign, -1);
      expect(rx.round(), 12);
      expect(rx.floor(), 12);
      expect(rx.ceil(), 12);
      expect(rx.truncate(), 12);
      expect(rx.roundToDouble(), 12.0);
      expect(rx.floorToDouble(), 12.0);
      expect(rx.ceilToDouble(), 12.0);
      expect(rx.truncateToDouble(), 12.0);
    });

    test('operators and methods return null when null', () {
      final rx = RxnInt();
      expect(rx & 10, isNull);
      expect(rx | 3, isNull);
      expect(rx ^ 5, isNull);
      expect(~rx, isNull);
      expect(rx << 2, isNull);
      expect(rx >> 2, isNull);
      expect(rx.modPow(4, 5), isNull);
      expect(rx.modInverse(7), isNull);
      expect(rx.gcd(18), isNull);
      expect(rx.isEven, isNull);
      expect(rx.isOdd, isNull);
      expect(rx.bitLength, isNull);
      expect(rx.toUnsigned(5), isNull);
      expect(rx.toSigned(5), isNull);
      expect(-rx, isNull);
      expect(rx.abs(), isNull);
      expect(rx.sign, isNull);
      expect(rx.round(), isNull);
      expect(rx.floor(), isNull);
      expect(rx.ceil(), isNull);
      expect(rx.truncate(), isNull);
      expect(rx.roundToDouble(), isNull);
      expect(rx.floorToDouble(), isNull);
      expect(rx.ceilToDouble(), isNull);
      expect(rx.truncateToDouble(), isNull);
    });
  });
}
