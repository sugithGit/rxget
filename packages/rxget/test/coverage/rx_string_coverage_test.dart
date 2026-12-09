import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

void main() {
  group('RxStringExt (non-nullable String)', () {
    test('+ concatenates without mutating the value', () async {
      final rx = Rx<String>('foo');
      final events = <String>[];
      rx.listen(events.add);

      expect(rx + 'bar', 'foobar');
      expect(rx.value, 'foo');

      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
    });

    test('comparison and search forward to the value', () {
      final rx = Rx<String>('banana');
      const s = 'banana';
      expect(RxStringExt(rx).compareTo('apple'), s.compareTo('apple'));
      expect(RxStringExt(rx).compareTo('banana'), 0);
      expect(RxStringExt(rx).compareTo('cherry'), s.compareTo('cherry'));
      expect(rx.endsWith('na'), isTrue);
      expect(rx.endsWith('ba'), isFalse);
      expect(rx.startsWith('ba'), isTrue);
      expect(rx.startsWith('na', 2), isTrue);
      expect(rx.startsWith(RegExp('n')), isFalse);
      expect(rx.indexOf('an'), 1);
      expect(rx.indexOf('an', 2), 3);
      expect(rx.lastIndexOf('an'), 3);
      expect(rx.lastIndexOf('an', 2), 1);
      expect(rx.contains('nan'), isTrue);
      expect(rx.contains('ban', 1), isFalse);
      expect(rx.contains(RegExp('n+')), isTrue);
    });

    test('isEmpty / isNotEmpty reflect the value', () {
      final rx = Rx<String>('');
      expect(rx.isEmpty, isTrue);
      expect(rx.isNotEmpty, isFalse);
      rx.value = 'x';
      expect(rx.isEmpty, isFalse);
      expect(rx.isNotEmpty, isTrue);
    });

    test('transformations forward to the value', () {
      final rx = Rx<String>('  Hello World  ');
      const s = '  Hello World  ';
      expect(rx.substring(2), s.substring(2));
      expect(rx.substring(2, 7), 'Hello');
      expect(rx.trim(), 'Hello World');
      expect(rx.trimLeft(), 'Hello World  ');
      expect(rx.trimRight(), '  Hello World');
      expect(Rx<String>('7').padLeft(3, '0'), '007');
      expect(Rx<String>('7').padLeft(3), '  7');
      expect(Rx<String>('7').padRight(3, '-'), '7--');
      expect(Rx<String>('7').padRight(3), '7  ');
      expect(rx.replaceAll('l', 'L'), s.replaceAll('l', 'L'));
      expect(Rx<String>('a,b,c').split(','), ['a', 'b', 'c']);
      expect(rx.toLowerCase(), s.toLowerCase());
      expect(rx.toUpperCase(), s.toUpperCase());
      expect(rx.value, s, reason: 'forwarding methods must not mutate');
    });

    test('codeUnits and runes forward to the value', () {
      final rx = Rx<String>('a\u{1F600}');
      expect(rx.codeUnits, 'a\u{1F600}'.codeUnits);
      expect(rx.runes.toList(), [0x61, 0x1F600]);
    });

    test('allMatches / matchAsPrefix use the value as a pattern', () {
      final rx = Rx<String>('ab');
      final matches = RxStringExt(rx).allMatches('abxabyab').toList();
      expect(matches.map((m) => m.start), [0, 3, 6]);
      expect(RxStringExt(rx).allMatches('abxabyab', 1).length, 2);

      final prefix = RxStringExt(rx).matchAsPrefix('abc');
      expect(prefix, isNotNull);
      expect(prefix!.group(0), 'ab');
      expect(RxStringExt(rx).matchAsPrefix('xabc'), isNull);
      expect(RxStringExt(rx).matchAsPrefix('xabc', 1)?.start, 1);
    });
  });

  group('RxnStringExt (nullable String)', () {
    test('+ treats null as empty string', () {
      expect(Rx<String?>(null) + 'bar', 'bar');
      expect(Rx<String?>('foo') + 'bar', 'foobar');
    });

    test('forwards when non-null', () {
      final rx = Rx<String?>('  Banana  ');
      const s = '  Banana  ';
      expect(RxnStringExt(rx).compareTo('  Apple'), s.compareTo('  Apple'));
      expect(rx.endsWith('  '), isTrue);
      expect(rx.startsWith('  B'), isTrue);
      expect(rx.startsWith('B', 2), isTrue);
      expect(rx.indexOf('an'), s.indexOf('an'));
      expect(rx.indexOf('an', 5), s.indexOf('an', 5));
      expect(rx.lastIndexOf('an'), s.lastIndexOf('an'));
      expect(rx.lastIndexOf('an', 4), s.lastIndexOf('an', 4));
      expect(rx.isEmpty, isFalse);
      expect(rx.isNotEmpty, isTrue);
      expect(Rx<String?>('').isEmpty, isTrue);
      expect(Rx<String?>('').isNotEmpty, isFalse);
      expect(rx.substring(2), s.substring(2));
      expect(rx.substring(2, 4), 'Ba');
      expect(rx.trim(), 'Banana');
      expect(rx.trimLeft(), 'Banana  ');
      expect(rx.trimRight(), '  Banana');
      expect(Rx<String?>('7').padLeft(3, '0'), '007');
      expect(Rx<String?>('7').padRight(3, '-'), '7--');
      expect(rx.contains('nan'), isTrue);
      expect(rx.contains('Ban', 3), isFalse);
      expect(rx.replaceAll('a', 'o'), '  Bonono  ');
      expect(Rx<String?>('a,b').split(','), ['a', 'b']);
      expect(Rx<String?>('ab').codeUnits, [0x61, 0x62]);
      expect(Rx<String?>('ab').runes?.toList(), [0x61, 0x62]);
      expect(rx.toLowerCase(), s.toLowerCase());
      expect(rx.toUpperCase(), s.toUpperCase());

      final pattern = Rx<String?>('ab');
      expect(
        RxnStringExt(pattern).allMatches('abab')?.map((m) => m.start),
        [0, 2],
      );
      expect(RxnStringExt(pattern).allMatches('abab', 1)?.length, 1);
      expect(RxnStringExt(pattern).matchAsPrefix('abc')?.group(0), 'ab');
      expect(RxnStringExt(pattern).matchAsPrefix('cab'), isNull);
    });

    test('returns null when the value is null', () {
      final rx = Rx<String?>(null);
      expect(RxnStringExt(rx).compareTo('a'), isNull);
      expect(rx.endsWith('a'), isNull);
      expect(rx.startsWith('a'), isNull);
      expect(rx.indexOf('a'), isNull);
      expect(rx.lastIndexOf('a'), isNull);
      expect(rx.isEmpty, isNull);
      expect(rx.isNotEmpty, isNull);
      expect(rx.substring(0), isNull);
      expect(rx.trim(), isNull);
      expect(rx.trimLeft(), isNull);
      expect(rx.trimRight(), isNull);
      expect(rx.padLeft(3), isNull);
      expect(rx.padRight(3), isNull);
      expect(rx.contains('a'), isNull);
      expect(rx.replaceAll('a', 'b'), isNull);
      expect(rx.split(','), isNull);
      expect(rx.codeUnits, isNull);
      expect(rx.runes, isNull);
      expect(rx.toLowerCase(), isNull);
      expect(rx.toUpperCase(), isNull);
      expect(RxnStringExt(rx).allMatches('a'), isNull);
      expect(RxnStringExt(rx).matchAsPrefix('a'), isNull);
    });
  });

  group('RxString', () {
    test('is a Comparable<String> and Pattern backed by its value', () {
      final rx = RxString('ab');
      expect(rx, isA<Comparable<String>>());
      expect(rx, isA<Pattern>());
      expect(rx.compareTo('aa'), 'ab'.compareTo('aa'));
      expect(rx.compareTo('ab'), 0);
      expect(rx.compareTo('ac'), 'ab'.compareTo('ac'));

      expect(rx.allMatches('abcab').map((m) => m.start), [0, 3]);
      expect(rx.allMatches('abcab', 1).map((m) => m.start), [3]);
      expect(rx.matchAsPrefix('abc')?.group(0), 'ab');
      expect(rx.matchAsPrefix('cab'), isNull);
      expect(rx.matchAsPrefix('cab', 1)?.start, 1);
    });

    test('works as a Pattern in String APIs and tracks value changes', () {
      final rx = RxString('o');
      expect('foo boo'.replaceAll(rx, '0'), 'f00 b00');
      rx.value = 'b';
      expect('foo boo'.split(rx), ['foo ', 'oo']);
    });

    test('.obs on a String creates an RxString', () async {
      final rx = 'hi'.obs;
      expect(rx, isA<RxString>());
      final events = <String>[];
      rx
        ..listen(events.add)
        ..value = 'there';
      await Future<void>.delayed(Duration.zero);
      expect(events, ['there']);
    });
  });

  group('RxnString', () {
    test('is a Comparable<String> and Pattern backed by its value', () {
      final rx = RxnString('ab');
      expect(rx, isA<Comparable<String>>());
      expect(rx, isA<Pattern>());
      expect(rx.compareTo('aa'), 'ab'.compareTo('aa'));
      expect(rx.compareTo('ab'), 0);
      expect(rx.allMatches('abcab').map((m) => m.start), [0, 3]);
      expect(rx.allMatches('abcab', 1).length, 1);
      expect(rx.matchAsPrefix('abc')?.group(0), 'ab');
      expect(rx.matchAsPrefix('cab'), isNull);
      expect('xabx'.replaceAll(rx, '-'), 'x-x');
    });

    test('Pattern / Comparable members throw when the value is null', () {
      final rx = RxnString();
      expect(rx.value, isNull);
      expect(() => rx.compareTo('a'), throwsA(isA<TypeError>()));
      expect(() => rx.allMatches('a'), throwsA(isA<TypeError>()));
      expect(() => rx.matchAsPrefix('a'), throwsA(isA<TypeError>()));
    });
  });
}
