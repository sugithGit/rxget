import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class Svc with GetLifeCycleMixin {
  int closes = 0;
  @override
  void onClose() => closes++;
}

class Foo {}

class Model {
  int n = 0;
}

class _S extends GetxState {
  @override
  void onClose() {}
}

class Ctrl extends GetxController<_S> {
  @override
  final state = _S();
  int ready = 0;
  @override
  void onReady() => ready++;
}

class FooBar {}

void main() {
  tearDown(Get.resetInstance);

  test('stream listen works after previous subscription cancelled', () async {
    final rx = 0.obs;
    final first = <int>[];
    final w1 = ever<int>(rx, first.add);
    rx.value = 1;
    await Future<void>.delayed(Duration.zero);
    w1.dispose();
    await Future<void>.delayed(Duration.zero);

    final second = <int>[];
    ever<int>(rx, second.add);
    rx.value = 2;
    await Future<void>.delayed(Duration.zero);
    expect(first, [1]);
    expect(second, [2]);
  });

  test('tag keys do not collide with other type names', () {
    Get.put<FooBar>(FooBar());
    expect(Get.isRegistered<Foo>(tag: 'Bar'), isFalse);
  });

  test('bindStream outside Obx is cancelled on close', () async {
    final rx = 0.obs;
    var cancelled = false;
    final ctrl = StreamController<int>(onCancel: () => cancelled = true);
    rx
      ..bindStream(ctrl.stream)
      ..close();
    await Future<void>.delayed(Duration.zero);
    expect(cancelled, isTrue);
    await ctrl.close();
  });

  test('resetInstance closes controllers', () {
    final s = Get.put(Svc());
    Get.resetInstance();
    expect(s.closes, 1);
  });

  testWidgets('GetInWidget deletes dep after parent rebuilds', (tester) async {
    late StateSetter set;
    var show = true;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (c, s) {
          set = s;
          return show
              ? GetInWidget(
                  dependencies: [GetIn<Svc>(Svc.new, lazy: false)],
                  child: const SizedBox(),
                )
              : const SizedBox();
        },
      ),
    );
    final svc = Get.find<Svc>();
    set(() {}); // parent rebuild -> new GetIn objects
    await tester.pump();
    set(() => show = false);
    await tester.pump();
    expect(Get.isRegistered<Svc>(), isFalse);
    expect(svc.closes, 1);
  });

  test('trigger notifies listeners even when the value is unchanged', () {
    final rx = 1.obs;
    var calls = 0;
    rx
      ..addListener(() => calls++)
      ..trigger(1);
    expect(calls, 1);
  });

  test('update() notifies after an in-place mutation', () {
    final rx = Model().obs;
    var calls = 0;
    rx
      ..addListener(() => calls++)
      ..update((m) => m!..n = 1)
      ..update((m) => m!..n = 2);
    expect(calls, 2);
    expect(rx.value.n, 2);
  });

  testWidgets('onReady is skipped for a controller deleted before the frame', (
    tester,
  ) async {
    final c = Get.put(Ctrl());
    Get.delete<Ctrl>();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(c.ready, 0);
  });

  testWidgets('writing inside Obx does not subscribe it to the written Rx', (
    tester,
  ) async {
    final read = 0.obs;
    final written = 0.obs;
    var builds = 0;
    await tester.pumpWidget(
      Obx(() {
        builds++;
        written.value = read.value;
        return const SizedBox();
      }),
    );
    written.value = 42;
    await tester.pump();
    await tester.pump();
    expect(builds, 1);
  });

  testWidgets('GetBuilder follows a changed id', (tester) async {
    final c = Get.put(Ctrl());
    var builds = 0;
    Widget app(String id) => GetBuilder<Ctrl>(
      id: id,
      builder: (_) {
        builds++;
        return const SizedBox();
      },
    );
    await tester.pumpWidget(app('a'));
    await tester.pumpWidget(app('b'));
    final before = builds;
    c.update(['b']);
    await tester.pump();
    expect(builds, before + 1);
    c.update(['a']);
    await tester.pump();
    expect(builds, before + 1);
  });

  testWidgets('GetBuilder without a registered controller explains itself', (
    tester,
  ) async {
    await tester.pumpWidget(GetBuilder<Ctrl>(builder: (_) => const SizedBox()));
    final error = tester.takeException();
    expect(error, isA<FlutterError>());
    expect('$error', contains('GetBuilder<Ctrl> could not find a "Ctrl"'));
  });

  test('primitive Rx values encode to JSON', () {
    expect(
      jsonEncode({
        'i': 5.obs,
        'd': 1.5.obs,
        's': 'x'.obs,
        'b': true.obs,
        'n': RxnInt(),
        'l': [1, 2].obs,
        'm': {'k': 1}.obs,
      }),
      '{"i":5,"d":1.5,"s":"x","b":true,"n":null,"l":[1,2],"m":{"k":1}}',
    );
  });

  test('toJson on a type without toJson() says so', () {
    expect(() => Foo().obs.toJson(), throwsA(isA<UnsupportedError>()));
  });

  group('nullable type arguments resolve to the registration', () {
    test('Get.find with a nullable type', () {
      final s = Get.put(Svc());
      final Svc? viaInference = Get.find();
      expect(viaInference, same(s));
      expect(Get.find<Svc?>(), same(s));
      expect(Get.findOrNull<Svc?>(), same(s));
      expect(Get.isRegistered<Svc?>(), isTrue);
    });

    test('tags still apply', () {
      final a = Get.put(Svc(), tag: 'a');
      expect(Get.find<Svc?>(tag: 'a'), same(a));
      expect(Get.isRegistered<Svc?>(), isFalse);
      expect(() => Get.find<Svc?>(), throwsA(isA<Exception>()));
    });

    test('lazy registrations start once through a nullable lookup', () {
      Get.lazyPut(Svc.new);
      final a = Get.find<Svc?>();
      final b = Get.find<Svc>();
      expect(a, same(b));
    });

    test('unregistered nullable lookups behave like non-nullable ones', () {
      expect(Get.findOrNull<Foo?>(), isNull);
      expect(Get.isRegistered<Foo?>(), isFalse);
      expect(() => Get.find<Foo?>(), throwsA(isA<Exception>()));
    });
  });
}
