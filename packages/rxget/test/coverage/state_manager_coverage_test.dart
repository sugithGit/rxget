import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';
import 'package:rxget/src/get_state_manager/src/simple/list_notifier.dart';

class _CounterState extends GetxState {
  @override
  void onClose() {}
}

class _Ctrl extends GetxController<_CounterState> {
  @override
  final state = _CounterState();
}

class PublicState extends GetxState {
  @override
  void onClose() {}
}

class _BadCtrl extends GetxController<PublicState> {
  @override
  final state = PublicState();
}

class _LifeCycle with GetLifeCycleMixin {
  _LifeCycle(this.context);
  final BuildContext context;
}

class _Counter extends ChangeNotifier {
  int value = 0;
  bool get listening => hasListeners;

  void bump() {
    value++;
    notifyListeners();
  }
}

class _GroupNotifier extends ListNotifier {
  void readGroup(Object id) => notifyGroupChildrens(id);
  void refreshId(Object id) => refreshGroup(id);
}

class _Flag extends InheritedWidget {
  const _Flag({required this.value, required super.child});
  final int value;

  @override
  bool updateShouldNotify(_Flag oldWidget) => value != oldWidget.value;
}

/// Reads the controller of the nearest `Binder<T>` and subscribes to it.
T _bound<T>(BuildContext context) {
  final element =
      context.getElementForInheritedWidgetOfExactType<Binder<T>>()!
          as BindElement<T>;
  context.dependOnInheritedElement(element);
  return element.controller;
}

Matcher _flutterErrorContaining(Object matcher) => isA<FlutterError>().having(
  (e) => e.toString(),
  'toString()',
  matcher,
);

void main() {
  tearDown(Get.reset);

  group('GetxController', () {
    test('asserts that the state class is private', () {
      expect(
        _BadCtrl.new,
        throwsA(
          isA<AssertionError>().having(
            (e) => e.message,
            'message',
            'State class for _BadCtrl must be private (start with "_")',
          ),
        ),
      );
    });
  });

  group('BindError', () {
    test('asks for a type argument when the controller is dynamic', () {
      expect(
        BindError(controller: 'dynamic', tag: null).toString(),
        startsWith('Error: please specify type [<T>]'),
      );
    });

    test('names the missing controller type', () {
      final error = BindError(controller: _Ctrl, tag: 'x');
      expect(error.tag, 'x');
      expect(
        error.toString(),
        startsWith('Error: No Bind<_Ctrl>  ancestor found.'),
      );
    });
  });

  group('Binder / BindElement', () {
    testWidgets('a non-global binder without init throws BindError', (
      tester,
    ) async {
      late BindElement<_Ctrl> element;
      await tester.pumpWidget(
        Binder<_Ctrl>(
          global: false,
          initState: (e) => element = e,
          child: const SizedBox(),
        ),
      );
      expect(
        () => element.controller,
        throwsA(
          isA<BindError<Object?>>().having(
            (e) => e.controller,
            'controller',
            _Ctrl,
          ),
        ),
      );
    });

    testWidgets(
      'a lazy global binder registers lazily and deletes on unmount',
      (
        tester,
      ) async {
        var created = 0;
        late BindElement<_Ctrl> element;
        await tester.pumpWidget(
          Binder<_Ctrl>(
            init: () {
              created++;
              return _Ctrl();
            },
            initState: (e) => element = e,
            child: const SizedBox(),
          ),
        );

        expect(created, 0);
        expect(Get.isPrepared<_Ctrl>(), isTrue);

        final controller = element.controller;
        expect(created, 1);
        expect(element.controller, same(controller));
        // The widget and the container share one instance, started once.
        expect(Get.find<_Ctrl>(), same(controller));
        expect(created, 1);
        expect(controller.initialized, isTrue);

        await tester.pumpWidget(const SizedBox());
        expect(Get.isRegistered<_Ctrl>(), isFalse);
        expect(controller.isClosed, isTrue);
      },
    );

    testWidgets('a non-global binder with create spawns from its context', (
      tester,
    ) async {
      late BindElement<_LifeCycle> element;
      await tester.pumpWidget(
        Binder<_LifeCycle>(
          global: false,
          create: _LifeCycle.new,
          initState: (e) => element = e,
          child: const SizedBox(),
        ),
      );

      expect(Get.isRegistered<_LifeCycle>(), isTrue);
      final controller = element.controller;
      expect(controller.context, same(element));
      expect(controller.initialized, isTrue);
      expect(element.controller, same(controller));

      await tester.pumpWidget(const SizedBox());
      expect(Get.isRegistered<_LifeCycle>(), isFalse);
    });

    testWidgets('rebuilds dependents for a plain Listenable controller', (
      tester,
    ) async {
      final counter = _Counter();
      addTearDown(counter.dispose);
      var builds = 0;

      await tester.pumpWidget(
        Binder<_Counter>(
          global: false,
          init: () => counter,
          child: Builder(
            builder: (context) {
              builds++;
              final c = _bound<_Counter>(context);
              return Text('${c.value}', textDirection: TextDirection.ltr);
            },
          ),
        ),
      );
      expect(find.text('0'), findsOneWidget);
      expect(counter.listening, isTrue);

      counter.bump();
      await tester.pump();
      expect(find.text('1'), findsOneWidget);
      expect(builds, 2);

      await tester.pumpWidget(const SizedBox());
      expect(counter.listening, isFalse);
    });

    testWidgets('rebuilds dependents for a StreamController controller', (
      tester,
    ) async {
      final controller = StreamController<int>();
      addTearDown(controller.close);
      var builds = 0;

      await tester.pumpWidget(
        Binder<StreamController<int>>(
          global: false,
          init: () => controller,
          child: Builder(
            builder: (context) {
              builds++;
              _bound<StreamController<int>>(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(builds, 1);
      expect(controller.hasListener, isTrue);

      controller.add(1);
      await tester.pump();
      await tester.pump();
      expect(builds, 2);

      await tester.pumpWidget(const SizedBox());
      expect(controller.hasListener, isFalse);
    });

    testWidgets('runs the element disposers on unmount', (tester) async {
      var disposed = 0;
      await tester.pumpWidget(
        GetBuilder<_Ctrl>(
          init: _Ctrl(),
          initState: (e) => e.disposers.add(() => disposed++),
          builder: (_) => const SizedBox(),
        ),
      );
      expect(disposed, 0);
      await tester.pumpWidget(const SizedBox());
      expect(disposed, 1);
    });

    testWidgets('forwards didChangeDependencies', (tester) async {
      late BindElement<_Ctrl> element;
      var calls = 0;

      Widget app(int flag) => _Flag(
        value: flag,
        child: GetBuilder<_Ctrl>(
          init: _Ctrl(),
          initState: (e) => element = e,
          didChangeDependencies: (e) {
            expect(e, same(element));
            calls++;
          },
          builder: (_) => const SizedBox(),
        ),
      );

      await tester.pumpWidget(app(0));
      expect(calls, 0);

      // Make the binder depend on _Flag, then change it.
      element.dependOnInheritedWidgetOfExactType<_Flag>();
      await tester.pumpWidget(app(1));
      expect(calls, 1);
    });
  });

  group('ListNotifier debug errors', () {
    tearDown(() => RxLifecycleDebug.stackFrameCount = 8);

    test('names the member used after close', () {
      final notifier = ListNotifierSingle()..dispose();
      expect(
        () => notifier.listenersLength,
        throwsA(
          _flutterErrorContaining(
            allOf(
              contains('A ListNotifierSingle was used after being closed.'),
              contains(
                'ListNotifierSingle.listenersLength was called after close().',
              ),
            ),
          ),
        ),
      );
    });

    test('truncates long stack traces to stackFrameCount frames', () {
      RxLifecycleDebug.stackFrameCount = 1;
      final notifier = ListNotifierSingle()..dispose();
      final truncated = predicate<List<String>>(
        (lines) =>
            lines.length == 2 &&
            RegExp(r'^\.\.\.\s+\(\d+ more frames\)$').hasMatch(lines.last),
        'one frame followed by "... (N more frames)"',
      );
      expect(
        () => notifier.listenersLength,
        throwsA(
          isA<FlutterError>().having(
            (e) => {
              for (final node
                  in e.diagnostics.whereType<DiagnosticsStackTrace>())
                node.name: node.value.toString().trim().split('\n'),
            },
            'stack trace sections',
            {
              'Where the ListNotifierSingle was declared': truncated,
              'Where the ListNotifierSingle was closed': truncated,
            },
          ),
        ),
      );
    });

    test('group members report use after close', () {
      final notifier = _GroupNotifier()
        ..debugLabel = 'groups'
        ..dispose();
      expect(
        () => notifier.addListenerId('a', () {}),
        throwsA(
          _flutterErrorContaining(
            allOf(
              contains(
                'The _GroupNotifier "groups" was used after being '
                'closed.',
              ),
              contains(
                '_GroupNotifier.addListenerId was called after '
                'close().',
              ),
            ),
          ),
        ),
      );
      expect(
        () => notifier.removeListenerId('a', () {}),
        throwsA(
          _flutterErrorContaining(
            contains('_GroupNotifier.removeListenerId was called'),
          ),
        ),
      );
      expect(
        () => notifier.readGroup('a'),
        throwsA(
          _flutterErrorContaining(
            contains('_GroupNotifier.notifyGroupChildrens was called'),
          ),
        ),
      );
    });
  });

  group('ListNotifier groups', () {
    test('notifyGroupChildrens subscribes the running scope to the group', () {
      final notifier = _GroupNotifier();
      var updates = 0;
      final scope = RxObserverScope(() => updates++)
        ..run(() => notifier.readGroup('a'));
      expect(notifier.containsId('a'), isTrue);

      notifier.refreshId('a');
      expect(updates, 1);
      notifier.refreshId('b');
      expect(updates, 1);

      scope.close();
      notifier.refreshId('a');
      expect(updates, 1);
      notifier.dispose();
    });

    test('notifyGroupChildrens outside a scope only creates the group', () {
      final notifier = _GroupNotifier()..readGroup('a');
      expect(notifier.containsId('a'), isTrue);
      notifier.dispose();
    });

    test('removeListenerId stops notifications for that listener', () {
      final notifier = _GroupNotifier();
      var calls = 0;
      void listener() => calls++;

      notifier
        ..addListenerId('x', listener)
        ..refreshId('x');
      expect(calls, 1);

      notifier
        ..removeListenerId('x', listener)
        ..refreshId('x');
      expect(calls, 1);

      // Removing from a group that does not exist is a no-op.
      notifier
        ..removeListenerId('missing', listener)
        ..dispose();
    });

    test('disposeId drops the whole group', () {
      var calls = 0;
      final notifier = _GroupNotifier()..addListenerId('y', () => calls++);
      expect(notifier.containsId('y'), isTrue);

      notifier.disposeId('y');
      expect(notifier.containsId('y'), isFalse);
      notifier.refreshId('y');
      expect(calls, 0);

      // Unknown ids are ignored.
      notifier
        ..disposeId('missing')
        ..dispose();
    });
  });

  group('RxObserverScope', () {
    test('run after close executes the body without subscribing', () {
      final count = 3.obs;
      var updates = 0;
      final scope = RxObserverScope(() => updates++)..close();

      expect(scope.isClosed, isTrue);
      expect(scope.run(() => count.value), 3);
      expect(count.listenersLength, 0);

      count.value = 4;
      expect(updates, 0);
      count.close();
    });

    test('close runs the collected disposers exactly once', () {
      var disposed = 0;
      final scope = RxObserverScope(() {});
      scope.disposers.add(() => disposed++);

      scope.close();
      expect(disposed, 1);
      expect(scope.disposers, isEmpty);

      scope.close();
      expect(disposed, 1);
    });
  });

  group('GetListenable', () {
    test('call() reads, and writes non-null values', () {
      final listenable = GetListenable<int?>(1);
      var notified = 0;
      listenable.addListener(() => notified++);

      expect(listenable(), 1);
      expect(notified, 0);

      expect(listenable(5), 5);
      expect(listenable.value, 5);
      expect(notified, 1);

      expect(listenable(null), 5, reason: 'null does not overwrite');
      expect(notified, 1);
      listenable.close();
    });

    test('toString prints the value', () {
      final listenable = GetListenable<String>('hello');
      expect(listenable.toString(), 'hello');
      listenable.close();
    });
  });

  group('element disposers', () {
    testWidgets('Obx exposes disposers collected while building', (
      tester,
    ) async {
      final source = StreamController<int>.broadcast();
      addTearDown(source.close);
      final count = 0.obs;
      var bound = false;

      await tester.pumpWidget(
        Obx(() {
          if (!bound) {
            bound = true;
            count.bindStream(source.stream);
          }
          return Text('${count.value}', textDirection: TextDirection.ltr);
        }),
      );

      final element =
          tester.element(find.byType(Obx)) as StatelessObserverComponent;
      expect(element.disposers, hasLength(1));
      expect(source.hasListener, isTrue);

      source.add(7);
      await tester.pump();
      await tester.pump();
      expect(find.text('7'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      expect(source.hasListener, isFalse);
      count.close();
    });

    testWidgets('Obl exposes disposers collected while running the effect', (
      tester,
    ) async {
      final source = StreamController<int>.broadcast();
      addTearDown(source.close);
      final count = 0.obs;
      var bound = false;

      await tester.pumpWidget(
        Obl(
          () {
            if (!bound) {
              bound = true;
              count.bindStream(source.stream);
            }
          },
          child: const SizedBox(),
        ),
      );

      final element =
          tester.element(find.byType(Obl)) as StatelessOblObserverComponent;
      expect(element.disposers, hasLength(1));

      await tester.pumpWidget(const SizedBox());
      expect(source.hasListener, isFalse);
      count.close();
    });
  });

  group('Obl effect errors', () {
    testWidgets('are reported to FlutterError and rethrown', (tester) async {
      final fail = false.obs;
      var runs = 0;

      await tester.pumpWidget(
        Obl(
          () {
            runs++;
            if (fail.value) {
              throw StateError('effect failed');
            }
          },
          child: const SizedBox(),
        ),
      );
      expect(runs, 1);

      final reported = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = reported.add;
      final uncaught = <Object>[];
      try {
        runZonedGuarded(
          () => fail.value = true,
          (error, stack) => uncaught.add(error),
        );
        await tester.pump();
      } finally {
        FlutterError.onError = previousOnError;
      }

      expect(runs, 2);
      expect(reported, hasLength(1));
      expect(reported.single.exception, isA<StateError>());
      expect(reported.single.library, 'Obl');
      expect(reported.single.context.toString(), 'while running Obl.effect');
      expect(uncaught, [isA<StateError>()]);

      await tester.pumpWidget(const SizedBox());
      fail.close();
    });
  });
}
