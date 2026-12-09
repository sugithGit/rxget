// ignore_for_file: non_constant_identifier_names

import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/error/error.dart';
import 'package:rxget_lint/src/lints/avoid_public_rx_declaration.dart';
import 'package:test/test.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

import '../src/rxget_rule_base.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(AvoidPublicRxDeclarationTest);
    defineReflectiveTests(MakeRxVariablePrivateTest);
  });
}

@reflectiveTest
class AvoidPublicRxDeclarationTest extends RxgetRuleTest {
  @override
  AbstractAnalysisRule createRule() => AvoidPublicRxDeclaration();

  void test_metadata() {
    final rule = AvoidPublicRxDeclaration();
    expect(rule.name, 'avoid_public_rx_declaration');
    expect(rule.diagnosticCode, AvoidPublicRxDeclaration.code);
    expect(AvoidPublicRxDeclaration.code.severity, DiagnosticSeverity.WARNING);
    expect(rule.description, AvoidPublicRxDeclaration.code.problemMessage);
    expect(
      AvoidPublicRxDeclaration.code.correctionMessage,
      contains('prefixing with "_"'),
    );
  }

  Future<void> test_publicObsField_inGetxState() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _CounterState extends GetxState {
  final count = 0.obs;
}
''';
    await assertDiagnostics(content, [lintAt(content, 'count = 0.obs')]);
    expect(
      ruleDiagnostics.single.message,
      contains('Rx variables must be declared as private'),
    );
  }

  Future<void> test_publicRxConstructorAndTypedFields() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _FormState extends GetxState {
  final name = Rx<String>('');
  final RxBool enabled = RxBool(false);
  Rxn<int>? maybe;
  late final RxList<int> items;
}
''';
    await assertDiagnostics(content, [
      lintAt(content, "name = Rx<String>('')"),
      lintAt(content, 'enabled = RxBool(false)'),
      lintAt(content, 'maybe'),
      lintAt(content, 'items'),
    ]);
  }

  Future<void> test_multipleVariablesInOneDeclaration() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  final a = 0.obs, _b = 1.obs, c = 'x'.obs;
}
''';
    await assertDiagnostics(content, [
      lintAt(content, 'a = 0.obs'),
      lintAt(content, "c = 'x'.obs"),
    ]);
  }

  Future<void> test_indirectGetxStateSubclass() async {
    const content = '''
import 'package:rxget/rxget.dart';

abstract class _BaseState extends GetxState {}

class _ChildState extends _BaseState {
  final count = 0.obs;
}
''';
    await assertDiagnostics(content, [lintAt(content, 'count = 0.obs')]);
  }

  Future<void> test_publicStateClass_isStillChecked() async {
    // Visibility of the class itself is another rule's concern.
    const content = '''
import 'package:rxget/rxget.dart';

class PublicState extends GetxState {
  final flag = RxBool(true);
}
''';
    await assertDiagnostics(content, [lintAt(content, 'flag = RxBool(true)')]);
  }

  Future<void> test_noLint_privateRxField() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class _CounterState extends GetxState {
  final _count = 0.obs;
  final _name = Rx<String>('');
  int get count => _count.value;
}
''');
  }

  Future<void> test_noLint_publicNonRxField() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  int plain = 0;
  final List<int> values = const [];
}
''');
  }

  Future<void> test_noLint_staticRxField() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  static final shared = 0.obs;
}
''');
  }

  Future<void> test_noLint_outsideGetxState() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class Service {
  final count = 0.obs;
}

class NoSuper {
  final RxInt value = RxInt(0);
}
''');
  }

  Future<void> test_noLint_notInClassDeclaration() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

mixin M {
  final count = 0.obs;
}

enum E {
  a;
  final value = 0;
}

final topLevel = 0.obs;
''');
  }

  Future<void> test_noLint_unrelatedGetxStateLookalike() async {
    // A `GetxState` declared outside rxget only counts when extended directly
    // by name; an indirect subclass is resolved by library and ignored.
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart' hide GetxState;

class GetxState {}

class _Base extends GetxState {}

class _Child extends _Base {
  final count = 0.obs;
}
''');
  }
}

@reflectiveTest
class MakeRxVariablePrivateTest extends RxgetRuleTest {
  @override
  AbstractAnalysisRule createRule() => AvoidPublicRxDeclaration();

  Future<void> test_prefixesVariableWithUnderscore() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _CounterState extends GetxState {
  final count = 0.obs;
}
''';
    await assertDiagnostics(content, [lintAt(content, 'count = 0.obs')]);

    final change = await computeFix(
      MakeRxVariablePrivate.new,
      ruleDiagnostics.single,
    );
    expect(applyChange(change), '''
import 'package:rxget/rxget.dart';

class _CounterState extends GetxState {
  final _count = 0.obs;
}
''');
    final edit = change.edits.single.edits.single;
    expect(edit.offset, content.indexOf('count = 0.obs'));
    expect(edit.length, 'count'.length);
    expect(edit.replacement, '_count');
  }

  Future<void> test_renamesEveryReferenceInTheLibrary() async {
    // Reads, writes (assignment, prefix, postfix), a field formal, a doc
    // comment reference and an access through a generic type are renamed;
    // an unrelated `count` is not.
    const content = '''
import 'package:rxget/rxget.dart';

class _S<T> extends GetxState {
  _S(this.count);

  /// See [count].
  RxInt count;

  void reset() {
    count = RxInt(0);
    count.value++;
  }
}

class Other {
  int count = 0;
}

void f(_S<int> s, Other o) {
  s.count = RxInt(1);
  print(s.count.value);
  o.count++;
  ++o.count;
}
''';
    await assertDiagnostics(content, [
      lint(content.indexOf('RxInt count;') + 'RxInt '.length, 'count'.length),
    ]);
    final change = await computeFix(
      MakeRxVariablePrivate.new,
      ruleDiagnostics.single,
    );
    expect(applyChange(change), '''
import 'package:rxget/rxget.dart';

class _S<T> extends GetxState {
  _S(this._count);

  /// See [_count].
  RxInt _count;

  void reset() {
    _count = RxInt(0);
    _count.value++;
  }
}

class Other {
  int count = 0;
}

void f(_S<int> s, Other o) {
  s._count = RxInt(1);
  print(s._count.value);
  o.count++;
  ++o.count;
}
''');
  }

  Future<void> test_renamesPrefixAndPostfixWrites() async {
    const content = '''
import 'package:rxget/rxget.dart';

class Box {
  int value = 0;
  Box operator +(int other) => this;
}

class Wrapper extends RxInt {
  Wrapper() : super(0);
  Wrapper operator +(int other) => this;
}

class _S extends GetxState {
  Wrapper counter = Wrapper();

  void bump() {
    counter++;
    ++counter;
    this.counter++;
  }
}
''';
    await assertDiagnostics(content, [lintAt(content, 'counter = Wrapper()')]);
    final change = await computeFix(
      MakeRxVariablePrivate.new,
      ruleDiagnostics.single,
    );
    expect(applyChange(change), content.replaceAll('counter', '_counter'));
  }

  Future<void> test_onlyRenamesTheReportedVariable() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  final a = 0.obs, b = 1.obs;
}
''';
    await assertDiagnostics(content, [
      lintAt(content, 'a = 0.obs'),
      lintAt(content, 'b = 1.obs'),
    ]);
    final second = ruleDiagnostics.firstWhere(
      (d) => d.offset == content.indexOf('b = 1.obs'),
    );
    final change = await computeFix(MakeRxVariablePrivate.new, second);
    expect(applyChange(change), contains('final a = 0.obs, _b = 1.obs;'));
  }

  Future<void> test_producerProperties() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  final count = 0.obs;
}
''';
    await assertDiagnostics(content, [lintAt(content, 'count = 0.obs')]);
    final producer = await createProducer(
      MakeRxVariablePrivate.new,
      ruleDiagnostics.single,
    );
    // ignore: invalid_use_of_protected_member
    expect(producer.applicability, CorrectionApplicability.singleLocation);
    expect(producer.fixKind!.id, 'rxget_lint.fix.makeRxVariablePrivate');
    expect(
      producer.fixKind!.message,
      'Make Rx variable private by adding "_" prefix',
    );
  }

  Future<void> test_noEdit_whenNodeIsNotAVariableDeclaration() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  final count = 0.obs;
}
''';
    await assertDiagnostics(content, [lintAt(content, 'count = 0.obs')]);
    // Point the fix at the class name instead of the variable.
    final change = await computeFixAt(
      MakeRxVariablePrivate.new,
      offset: content.indexOf('_S'),
      length: 2,
    );
    expect(change.edits, isEmpty);
  }

  Future<void> test_noEdit_whenVariableIsAlreadyPrivate() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _S extends GetxState {
  final _count = 0.obs;
}
''';
    await assertNoDiagnostics(content);
    final change = await computeFixAt(
      MakeRxVariablePrivate.new,
      offset: content.indexOf('_count = 0.obs'),
      length: '_count = 0.obs'.length,
    );
    expect(change.edits, isEmpty);
  }
}
