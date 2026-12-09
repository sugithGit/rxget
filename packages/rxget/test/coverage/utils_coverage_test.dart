import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

void main() {
  group('Get.toEnd', () {
    test('runs the computation after the current synchronous code', () async {
      final order = <String>[];
      final result = Get.toEnd(() {
        order.add('computation');
        return 42;
      });
      order.add('sync');

      expect(order, ['sync']);
      expect(await result, 42);
      expect(order, ['sync', 'computation']);
    });

    test('awaits an asynchronous computation', () async {
      final result = Get.toEnd(() async => 'done');
      expect(await result, 'done');
    });
  });

  group('Get.asap', () {
    test('without a condition, defers the computation', () async {
      final order = <String>[];
      final result = Get.asap(() {
        order.add('computation');
        return 1;
      });
      order.add('sync');

      expect(order, ['sync']);
      expect(await result, 1);
      expect(order, ['sync', 'computation']);
    });

    test('defers the computation when the condition is false', () async {
      final order = <String>[];
      var conditionCalls = 0;
      final result = Get.asap(
        () {
          order.add('computation');
          return 2;
        },
        condition: () {
          conditionCalls++;
          return false;
        },
      );
      order.add('sync');

      expect(conditionCalls, 1);
      expect(order, ['sync']);
      expect(await result, 2);
      expect(order, ['sync', 'computation']);
    });

    test(
      'runs the computation immediately when the condition is true',
      () async {
        final order = <String>[];
        final result = Get.asap(
          () {
            order.add('computation');
            return 3;
          },
          condition: () => true,
        );
        order.add('sync');

        expect(order, ['computation', 'sync']);
        expect(await result, 3);
      },
    );
  });
}
