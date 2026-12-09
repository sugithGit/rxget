// Exercises the deprecated `key:` parameters on purpose.
// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class _Svc with GetLifeCycleMixin {
  _Svc(this.id);

  final int id;
  int closes = 0;

  @override
  void onClose() {
    closes++;
    super.onClose();
  }
}

void main() {
  late List<String> logs;
  late LogWriterCallback previousLog;

  setUp(() {
    logs = <String>[];
    previousLog = Get.log;
    Get.log = (text, {isError = false}) => logs.add(text);
  });

  tearDown(() {
    Get.log = previousLog;
    Get.reset();
  });

  group('InstanceInfo', () {
    test('toString describes a registered instance', () {
      Get.put(_Svc(1), permanent: true);
      expect(
        Get.getInstanceInfo<_Svc>().toString(),
        'InstanceInfo(isPermanent: true, isSingleton: true, '
        'isRegistered: true, isPrepared: false, isInit: true)',
      );
    });

    test('toString describes a lazy, not yet built instance', () {
      Get.lazyPut(() => _Svc(1));
      expect(
        Get.getInstanceInfo<_Svc>().toString(),
        'InstanceInfo(isPermanent: false, isSingleton: true, '
        'isRegistered: true, isPrepared: true, isInit: false)',
      );
    });

    test('toString describes an unregistered type', () {
      expect(
        Get.getInstanceInfo<_Svc>().toString(),
        'InstanceInfo(isPermanent: null, isSingleton: null, '
        'isRegistered: false, isPrepared: false, isInit: null)',
      );
    });
  });

  group('Get.put on an existing registration', () {
    test('returns the existing instance and logs why', () {
      final first = Get.put(_Svc(1));
      final second = Get.put(_Svc(2));

      expect(second, same(first));
      expect(Get.find<_Svc>().id, 1);
      expect(
        logs,
        contains(
          'Get.put<_Svc>() was ignored because "_Svc" is already registered; '
          'the existing instance is returned. Use Get.replace<_Svc>() to swap '
          'it, or Get.delete<_Svc>() first.',
        ),
      );
    });

    test('names the tag in the log', () {
      Get
        ..put(_Svc(1), tag: 'a')
        ..put(_Svc(2), tag: 'a');
      expect(
        logs,
        contains(startsWith('Get.put<_Svc>(tag: "a") was ignored')),
      );
    });
  });

  group('Get.find on a missing registration', () {
    test('throws an Exception explaining how to register', () {
      expect(
        () => Get.find<_Svc>(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains(
              '"_Svc" not found. Register it first with "Get.put<_Svc>(...)", '
              '"Get.lazyPut<_Svc>(() => ...)" or a "GetInWidget" above this '
              'widget.',
            ),
          ),
        ),
      );
    });

    test('mentions the tag', () {
      expect(
        () => Get.find<_Svc>(tag: 't'),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            allOf(
              contains('"_Svc" with tag "t" not found.'),
              contains('"Get.put<_Svc>(..., tag: "t")"'),
              contains('"Get.lazyPut<_Svc>(() => ..., tag: "t")"'),
            ),
          ),
        ),
      );
    });
  });

  group('markAsDirty', () {
    test('a dirty registration is replaced by the next put, and the stale '
        'instance is closed by the following delete', () {
      final stale = Get.put(_Svc(1));
      Get.markAsDirty<_Svc>();

      final fresh = Get.put(_Svc(2));
      expect(fresh, isNot(same(stale)));
      expect(Get.find<_Svc>(), same(fresh));

      // Mark the new registration dirty too: delete now closes the instance
      // it replaced (lateRemove), and keeps the fresh one registered.
      Get.markAsDirty<_Svc>();
      logs.clear();
      expect(Get.delete<_Svc>(), isFalse);
      expect(stale.closes, 1);
      expect(fresh.closes, 0);
      expect(Get.isRegistered<_Svc>(), isTrue);
      expect(logs, contains('"_Svc" deleted from memory'));

      // A second delete removes the fresh registration for good.
      expect(Get.delete<_Svc>(), isTrue);
      expect(fresh.closes, 1);
      expect(Get.isRegistered<_Svc>(), isFalse);
    });

    test('deleting a dirty registration with nothing to late-remove deletes '
        'it', () {
      final svc = Get.put(_Svc(1));
      Get.markAsDirty<_Svc>();
      expect(Get.delete<_Svc>(), isTrue);
      expect(svc.closes, 1);
      expect(Get.isRegistered<_Svc>(), isFalse);
    });

    test('does not affect permanent registrations', () {
      final first = Get.put(_Svc(1), permanent: true);
      Get.markAsDirty<_Svc>();
      expect(Get.put(_Svc(2)), same(first));
    });

    test('is a no-op for unregistered types and unknown legacy keys', () {
      Get
        ..markAsDirty<_Svc>()
        ..markAsDirty<_Svc>(key: 'nothing');
      expect(Get.isRegistered<_Svc>(), isFalse);
    });

    test('accepts a legacy string key', () {
      final first = Get.put(_Svc(1), tag: 'x');
      Get.markAsDirty<_Svc>(key: '_Svcx');
      final second = Get.put(_Svc(2), tag: 'x');
      expect(second, isNot(same(first)));
    });
  });

  group('legacy string keys', () {
    test('delete resolves "TypeTag" keys', () {
      final svc = Get.put(_Svc(1), tag: 'x');
      expect(Get.delete<Object>(key: '_Svcx'), isTrue);
      expect(svc.closes, 1);
      expect(Get.isRegistered<_Svc>(tag: 'x'), isFalse);
    });

    test('delete with an unknown key reports it as already removed', () {
      Get.put(_Svc(1));
      expect(Get.delete<Object>(key: 'Unknown'), isFalse);
      expect(logs, contains('Instance "Unknown" already removed.'));
      expect(Get.isRegistered<_Svc>(), isTrue);
    });

    test('reload resolves the key and rebuilds on next find', () {
      var built = 0;
      Get.lazyPut(() => _Svc(++built));
      final first = Get.find<_Svc>();
      Get.reload<Object>(key: '_Svc');
      expect(first.closes, 1);
      expect(Get.find<_Svc>().id, 2);
    });
  });
}
