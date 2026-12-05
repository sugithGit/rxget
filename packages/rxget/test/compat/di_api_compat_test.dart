// Backward-compatibility suite for the dependency-injection API.
//
// Every test here describes behaviour that existing apps rely on, written the
// way 1.0.0 code was written. It must pass on the 1.0.0 implementation and on
// the current one.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

abstract class Api {
  String get name;
}

class RealApi implements Api {
  @override
  String get name => 'real';
}

class FakeApi implements Api {
  @override
  String get name => 'fake';
}

class Service with GetLifeCycleMixin {
  Service([this.id = 0]) {
    created++;
  }
  static int created = 0;
  final int id;
  int inits = 0;
  int readies = 0;
  int closes = 0;

  @override
  void onInit() {
    super.onInit();
    inits++;
  }

  @override
  void onReady() {
    super.onReady();
    readies++;
  }

  @override
  void onClose() {
    closes++;
    super.onClose();
  }
}

class Plain {}

class Repo {
  Repo(this.api);
  final Api api;
}

void main() {
  setUp(() => Service.created = 0);
  tearDown(() {
    Get.smartManagement = SmartManagement.full;
    Get.resetInstance();
  });

  group('put / find', () {
    test('put returns the instance and find returns the same one', () {
      final s = Get.put(Service());
      expect(Get.find<Service>(), same(s));
      expect(Get<Service>(), same(s)); // call() shorthand
    });

    test('find of an unregistered type throws', () {
      expect(() => Get.find<Plain>(), throwsA(isA<Exception>()));
    });

    test('findOrNull returns null when missing', () {
      expect(Get.findOrNull<Plain>(), isNull);
      final p = Get.put(Plain());
      expect(Get.findOrNull<Plain>(), same(p));
    });

    test('tags register independent instances', () {
      final a = Get.put(Service(1), tag: 'a');
      final b = Get.put(Service(2), tag: 'b');
      expect(Get.find<Service>(tag: 'a'), same(a));
      expect(Get.find<Service>(tag: 'b'), same(b));
      expect(Get.isRegistered<Service>(), isFalse);
      expect(Get.isRegistered<Service>(tag: 'a'), isTrue);
    });

    test('a second put of the same type keeps the first instance', () {
      final first = Get.put(Service(1));
      final second = Get.put(Service(2));
      expect(second, same(first));
      expect(Get.find<Service>().id, 1);
    });

    test('abstract types resolve to the registered implementation', () {
      Get.put<Api>(RealApi());
      expect(Get.find<Api>().name, 'real');
      expect(Get.isRegistered<RealApi>(), isFalse);
    });

    test('generic types are distinct registrations', () {
      Get
        ..put<List<int>>([1])
        ..put<List<String>>(['a']);
      expect(Get.find<List<int>>(), [1]);
      expect(Get.find<List<String>>(), ['a']);
    });

    test('dependencies can be built from other dependencies', () {
      Get
        ..put<Api>(FakeApi())
        ..lazyPut(() => Repo(Get.find()));
      expect(Get.find<Repo>().api.name, 'fake');
    });

    test('putOrFind creates once, then returns the existing one', () {
      final a = Get.putOrFind(Service.new);
      final b = Get.putOrFind(Service.new);
      expect(b, same(a));
      expect(Service.created, 1);
    });
  });

  group('lazyPut', () {
    test('the builder runs on first find, once', () {
      Get.lazyPut(Service.new);
      expect(Service.created, 0);
      expect(Get.isRegistered<Service>(), isTrue);
      expect(Get.isPrepared<Service>(), isTrue);
      final a = Get.find<Service>();
      final b = Get.find<Service>();
      expect(b, same(a));
      expect(Service.created, 1);
      expect(Get.isPrepared<Service>(), isFalse);
    });

    test('without fenix, find after delete throws', () {
      Get
        ..lazyPut(Service.new)
        ..find<Service>()
        ..delete<Service>();
      expect(() => Get.find<Service>(), throwsA(isA<Exception>()));
    });

    test('with fenix, find after delete recreates', () {
      Get.lazyPut(Service.new, fenix: true);
      final first = Get.find<Service>();
      Get.delete<Service>();
      final second = Get.find<Service>();
      expect(second, isNot(same(first)));
      expect(first.closes, 1);
    });

    test('SmartManagement.keepFactory makes lazyPut fenix by default', () {
      Get
        ..smartManagement = SmartManagement.keepFactory
        ..lazyPut(Service.new);
      final first = Get.find<Service>();
      Get.delete<Service>();
      expect(Get.find<Service>(), isNot(same(first)));
    });

    test('a second lazyPut does not override the first', () {
      Get
        ..lazyPut(() => Service(1))
        ..lazyPut(() => Service(2));
      expect(Get.find<Service>().id, 1);
    });
  });

  group('spawn', () {
    test('every find creates a new instance', () {
      Get.spawn(Service.new);
      expect(Get.find<Service>(), isNot(same(Get.find<Service>())));
    });

    test('abstract type factory', () {
      Get.spawn<Api>(FakeApi.new);
      expect(Get.find<Api>().name, 'fake');
    });
  });

  group('delete', () {
    test('returns true and calls onClose once', () {
      final s = Get.put(Service());
      expect(Get.delete<Service>(), isTrue);
      expect(Get.isRegistered<Service>(), isFalse);
      expect(s.closes, 1);
      expect(s.isClosed, isTrue);
    });

    test('returns false when nothing is registered', () {
      expect(Get.delete<Service>(), isFalse);
    });

    test('permanent instances survive delete unless forced', () {
      final s = Get.put(Service(), permanent: true);
      expect(Get.delete<Service>(), isFalse);
      expect(Get.find<Service>(), same(s));
      expect(Get.delete<Service>(force: true), isTrue);
      expect(s.closes, 1);
    });

    test('tagged delete only removes that tag', () {
      Get
        ..put(Service(1), tag: 'a')
        ..put(Service(2), tag: 'b')
        ..delete<Service>(tag: 'a');
      expect(Get.isRegistered<Service>(tag: 'a'), isFalse);
      expect(Get.isRegistered<Service>(tag: 'b'), isTrue);
    });

    test('deleteAll removes non-permanent, force removes all', () {
      Get
        ..put(Service(), tag: 'temp')
        ..put(Service(), tag: 'perm', permanent: true)
        ..deleteAll();
      expect(Get.isRegistered<Service>(tag: 'temp'), isFalse);
      expect(Get.isRegistered<Service>(tag: 'perm'), isTrue);
      Get.deleteAll(force: true);
      expect(Get.isRegistered<Service>(tag: 'perm'), isFalse);
    });

    test('a deleted type can be registered again', () {
      Get
        ..put(Service(1))
        ..delete<Service>()
        ..put(Service(2));
      expect(Get.find<Service>().id, 2);
    });

    test('reset clears everything', () {
      Get
        ..put(Service())
        ..put(Plain(), permanent: true)
        ..reset();
      expect(Get.isRegistered<Service>(), isFalse);
      expect(Get.isRegistered<Plain>(), isFalse);
    });
  });

  group('replace / reload', () {
    test('replace swaps the instance and closes the old one', () {
      final old = Get.put<Api>(RealApi());
      Get.replace<Api>(FakeApi());
      expect(Get.find<Api>(), isNot(same(old)));
      expect(Get.find<Api>().name, 'fake');
    });

    test('replace keeps a permanent registration permanent', () {
      Get
        ..put<Api>(RealApi(), permanent: true)
        ..replace<Api>(FakeApi());
      expect(Get.delete<Api>(), isFalse);
      expect(Get.getInstanceInfo<Api>().isPermanent, isTrue);
    });

    test('lazyReplace registers a lazy builder', () {
      Get
        ..put<Api>(RealApi())
        ..lazyReplace<Api>(FakeApi.new);
      expect(Get.isPrepared<Api>(), isTrue);
      expect(Get.find<Api>().name, 'fake');
    });

    test('reload recreates from the builder on next find', () {
      Get.lazyPut(Service.new);
      final first = Get.find<Service>();
      Get.reload<Service>();
      expect(first.closes, 1);
      expect(Get.find<Service>(), isNot(same(first)));
    });

    test('reload skips permanent unless forced', () {
      Get.lazyPut(Service.new, permanent: true);
      final first = Get.find<Service>();
      Get.reload<Service>();
      expect(Get.find<Service>(), same(first));
      Get.reload<Service>(force: true);
      expect(Get.find<Service>(), isNot(same(first)));
    });

    test('reloadAll recreates every non-permanent lazy instance', () {
      Get
        ..lazyPut(Service.new)
        ..lazyPut(Plain.new, permanent: true);
      final s = Get.find<Service>();
      final p = Get.find<Plain>();
      Get.reloadAll();
      expect(Get.find<Service>(), isNot(same(s)));
      expect(Get.find<Plain>(), same(p));
    });
  });

  group('getInstanceInfo', () {
    test('describes a lazy registration before and after find', () {
      Get.lazyPut(Service.new);
      var info = Get.getInstanceInfo<Service>();
      expect(info.isRegistered, isTrue);
      expect(info.isSingleton, isTrue);
      expect(info.isCreate, isFalse);
      expect(info.isPermanent, isFalse);
      expect(info.isPrepared, isTrue);
      expect(info.isInit, isFalse);

      Get.find<Service>();
      info = Get.getInstanceInfo<Service>();
      expect(info.isPrepared, isFalse);
      expect(info.isInit, isTrue);
    });

    test('describes a missing registration', () {
      final info = Get.getInstanceInfo<Plain>();
      expect(info.isRegistered, isFalse);
      expect(info.isPermanent, isNull);
    });

    test('spawn is a factory', () {
      Get.spawn(Plain.new);
      expect(Get.getInstanceInfo<Plain>().isCreate, isTrue);
    });
  });

  group('lifecycle', () {
    testWidgets('onInit once on registration, onReady after a frame, '
        'onClose on delete', (t) async {
      await t.pumpWidget(const SizedBox());
      final s = Get.put(Service());
      expect(s.initialized, isTrue);
      expect(s.inits, 1);
      expect(s.readies, 0);

      Get.find<Service>();
      expect(s.inits, 1);

      WidgetsBinding.instance.scheduleFrame();
      await t.pump();
      expect(s.readies, 1);

      Get.delete<Service>();
      expect(s.closes, 1);
      expect(s.isClosed, isTrue);
    });

    test('lazyPut starts the lifecycle on first find', () {
      Get.lazyPut(Service.new);
      final s = Get.find<Service>();
      expect(s.inits, 1);
    });

    test('plain classes need no lifecycle', () {
      final p = Get.put(Plain());
      expect(Get.delete<Plain>(), isTrue);
      expect(Get.isRegistered<Plain>(), isFalse);
      expect(p, isNotNull);
    });
  });

  group('logging', () {
    test('a custom log writer receives error logs', () {
      final previous = Get.log;
      final messages = <String>[];
      Get.log = (text, {isError = false}) {
        if (isError) {
          messages.add(text);
        }
      };
      try {
        Get
          ..put(Service(), permanent: true)
          ..delete<Service>(); // refused: permanent
      } finally {
        Get.log = previous;
      }
      expect(messages, isNotEmpty);
    });
  });
}
