import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class _InferredState extends GetxState {
  final _value = 'inferred'.obs;
  String get value => _value.value;

  @override
  void onClose() => _value.close();
}

class AutoInferredController extends GetxController<_InferredState> {
  @override
  final state = _InferredState();
}

void main() {
  setUp(() {
    Get.resetInstance();
  });

  tearDown(() {
    Get.resetInstance();
  });

  testWidgets('GetIn should infer type automatically without explicit generic', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GetInWidget(
          dependencies: [
            // No <AutoInferredController> here, relying on inference
            GetIn(() => AutoInferredController()),
          ],
          child: Builder(
            builder: (context) {
              // This should work if T was inferred correctly as AutoInferredController
              final ctrl = Get.find<AutoInferredController>();
              return Text('Value: ${ctrl.state.value}');
            },
          ),
        ),
      ),
    );

    expect(find.text('Value: inferred'), findsOneWidget);
  });
}
