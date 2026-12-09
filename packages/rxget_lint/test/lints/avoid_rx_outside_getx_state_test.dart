// ignore_for_file: non_constant_identifier_names

import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/error/error.dart';
// Diagnostic codes for expected compile errors are not exported publicly.
// ignore: implementation_imports
import 'package:analyzer/src/diagnostic/diagnostic.dart' as diag;
import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:rxget_lint/src/lints/avoid_rx_outside_getx_state.dart';
import 'package:test/test.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

import '../src/rxget_rule_base.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(AvoidRxOutsideGetxStateTest);
  });
}

@reflectiveTest
class AvoidRxOutsideGetxStateTest extends RxgetRuleTest {
  @override
  AbstractAnalysisRule createRule() => AvoidRxOutsideGetxState();

  void test_metadata() {
    final rule = AvoidRxOutsideGetxState();
    expect(rule.name, 'avoid_rx_outside_getx_state');
    expect(rule.diagnosticCode, AvoidRxOutsideGetxState.code);
    expect(AvoidRxOutsideGetxState.code.severity, DiagnosticSeverity.WARNING);
    expect(rule.description, AvoidRxOutsideGetxState.code.problemMessage);
    expect(AvoidRxOutsideGetxState.code.correctionMessage, isNull);
  }

  Future<void> test_obsFieldInPlainClass() async {
    const content = '''
import 'package:rxget/rxget.dart';

class MyService {
  final _count = 0.obs;
}
''';
    await assertDiagnostics(content, [lintAt(content, '_count = 0.obs')]);
    expect(
      ruleDiagnostics.single.message,
      contains('should only be declared inside a GetxState subclass'),
    );
  }

  Future<void> test_rxConstructorsAndTypes_inClassWithOtherSuperclass() async {
    const content = '''
import 'package:rxget/rxget.dart';

class Base {}

class Controller extends Base {
  final name = Rx<String>('');
  final RxBool loading = RxBool(false);
  final items = <int>[].obs;
  late Rxn<int> maybe;
  final a = 1.obs, b = 2;
}
''';
    await assertDiagnostics(content, [
      lintAt(content, "name = Rx<String>('')"),
      lintAt(content, 'loading = RxBool(false)'),
      lintAt(content, 'items = <int>[].obs'),
      lintAt(content, 'maybe'),
      lintAt(content, 'a = 1.obs'),
    ]);
  }

  Future<void> test_subclassOfRxType_isRx() async {
    // The declared type extends an rxget Rx class (supertype-chain check).
    const content = '''
import 'package:rxget/rxget.dart';

class Counter extends RxInt {
  Counter() : super(0);
}

class Holder {
  final counter = Counter();
}
''';
    await assertDiagnostics(content, [lintAt(content, 'counter = Counter()')]);
  }

  Future<void> test_noLint_resolvedTypesNotFromRxget() async {
    // Everything here resolves, and nothing resolves to rxget, so nothing is
    // reported even though the names and `.obs` look like rxget's.
    await assertNoDiagnostics('''
import 'package:rxget_lookalike/rxget_lookalike.dart' as look;

class RxBool {
  RxBool(this.value);
  bool value;
}

extension on String {
  String obs() => this;
}

class Holder {
  final lookalike = look.RxInt(0);
  final local = RxBool(true);
  late RxBool annotated;
  final callObs = 'x'.obs();
  final plain = 0;
  void Function()? callback;
}
''');
  }

  Future<void> test_resolvedThroughInitializerType() async {
    // The declared type hides the Rx, the initializer's static type does not.
    const content = '''
import 'package:rxget/rxget.dart';

class Holder {
  final Object hidden = 0.obs;
}
''';
    await assertDiagnostics(content, [lintAt(content, 'hidden = 0.obs')]);
  }

  Future<void> test_syntacticFallbacks_whenNothingResolves() async {
    // rxget not imported yet: the rule falls back to the source text — `.obs`
    // access/call, an Rx-named constructor call, an Rx-named type.
    const content = '''
const seed = 1;

class Holder {
  final literalObs = 0.obs;
  final prefixedObs = seed.obs;
  final callObs = 'x'.obs<String>();
  final created = RxInt(0);
  late RxBool annotated;
  final notObs = 0.obsCall();
  final other = foo.RxInt(0);
  // ignore: unnecessary_new
  final withNew = new RxString('');
}
''';
    await assertDiagnostics(content, [
      error(diag.undefinedGetter, 55, 3),
      lintAt(content, 'literalObs = 0.obs'),
      error(diag.undefinedGetter, 87, 3),
      lintAt(content, 'prefixedObs = seed.obs'),
      error(diag.undefinedMethod, 114, 3),
      lintAt(content, "callObs = 'x'.obs<String>()"),
      error(diag.undefinedMethod, 147, 5),
      lintAt(content, 'created = RxInt(0)'),
      error(diag.undefinedClass, 164, 6),
      lintAt(content, 'annotated'),
      error(diag.undefinedMethod, 201, 7),
      error(diag.undefinedIdentifier, 228, 3),
      lintAt(content, "withNew = new RxString('')"),
      error(diag.newWithNonType, 293, 8),
    ]);
  }

  Future<void> test_noLint_insideGetxState() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  final _count = 0.obs;
  final publicIsOtherRulesConcern = 0.obs;
}

class _Child extends _S {
  final _name = 'x'.obs;
}
''');
  }

  Future<void> test_noLint_staticField() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class Config {
  static final counter = 0.obs;
}
''');
  }

  Future<void> test_noLint_nonRxFields() async {
    await assertNoDiagnostics('''
class Plain {
  int a = 0;
  final List<String> b = const [];
  String? c;
}
''');
  }

  Future<void> test_noLint_fieldsNotInClassDeclaration() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

mixin M {
  final count = 0.obs;
}

extension E on int {
  static final shared = 0.obs;
}

final topLevel = 0.obs;

void f() {
  final local = 0.obs;
  print(local);
}
''');
  }
}
