import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('everAll with stream callbacks', () {
    test(
      'delivers values, errors and done events from every listener',
      () async {
        final a = 0.obs;
        final b = ''.obs;
        final values = <Object?>[];
        final errors = <Object>[];
        var done = 0;

        final worker = everAll(
          [a, b],
          values.add,
          onError: (Object error) => errors.add(error),
          onDone: () => done++,
        );

        a.value = 1;
        b.value = 'x';
        await _flush();
        expect(values, [1, 'x']);

        a.addError('boom');
        await _flush();
        expect(errors, ['boom']);
        expect(values, [1, 'x']);

        a.close();
        await _flush();
        expect(done, 1);

        worker.dispose();
        expect(worker.disposed, isTrue);
        b.value = 'y';
        await _flush();
        expect(values, [1, 'x'], reason: 'disposed worker must not deliver');
        b.close();
      },
    );

    test('skips values while the condition is false', () async {
      final a = 0.obs;
      var enabled = false;
      final values = <Object?>[];

      final worker = everAll(
        [a],
        values.add,
        condition: () => enabled,
        onDone: () {},
      );

      a.value = 1;
      await _flush();
      expect(values, isEmpty);

      enabled = true;
      a.value = 2;
      await _flush();
      expect(values, [2]);

      worker.dispose();
      a.close();
    });
  });

  group('once with stream callbacks', () {
    test('fires once when the condition is met, then cancels', () async {
      final count = 0.obs;
      final values = <int>[];
      final errors = <Object>[];

      final worker = once(
        count,
        values.add,
        condition: () => count.untrackedValue > 1,
        onError: (Object error) => errors.add(error),
      );

      count.value = 1;
      await _flush();
      expect(values, isEmpty);
      expect(worker.disposed, isFalse);

      count.addError(StateError('bad'));
      await _flush();
      expect(errors, [isA<StateError>()]);
      expect(worker.disposed, isFalse);

      count.value = 2;
      await _flush();
      expect(values, [2]);
      expect(worker.disposed, isTrue);

      count.value = 3;
      await _flush();
      expect(values, [2]);
      count.close();
    });

    test('onDone is called when the variable closes before firing', () async {
      final count = 0.obs;
      var done = 0;
      final values = <int>[];

      final worker = once(count, values.add, onDone: () => done++);

      count.close();
      await _flush();
      expect(done, 1);
      expect(values, isEmpty);
      worker.dispose();
    });
  });

  group('listener workers', () {
    test('calling the raw worker callback does not stop the worker', () async {
      final count = 0.obs;
      final values = <int>[];
      final worker = ever(count, values.add);

      // For listener-based workers the `worker` callback is a no-op: the
      // listener is removed by dispose(), not by this callback.
      await worker.worker();
      expect(worker.disposed, isFalse);

      count.value = 1;
      await _flush();
      expect(values, [1]);

      worker();
      expect(worker.disposed, isTrue);
      count.value = 2;
      await _flush();
      expect(values, [1]);
      count.close();
    });

    test('Workers.dispose disposes only the workers still running', () async {
      final count = 0.obs;
      final everValues = <int>[];
      final onceValues = <int>[];
      final w1 = ever(count, everValues.add);
      final w2 = once(count, onceValues.add)..dispose();

      Workers([w1, w2]).dispose();
      expect(w1.disposed, isTrue);
      expect(w2.disposed, isTrue);

      count.value = 5;
      await _flush();
      expect(everValues, isEmpty);
      expect(onceValues, isEmpty);
      count.close();
    });
  });
}
