// ignore_for_file: non_constant_identifier_names

import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/error/error.dart';
// Diagnostic codes for expected compile errors are not exported publicly.
// ignore: implementation_imports
import 'package:analyzer/src/diagnostic/diagnostic.dart' as diag;
import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:rxget_lint/src/lints/getx_state_must_be_private.dart';
import 'package:test/test.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

import '../src/rxget_rule_base.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(GetxStateMustBePrivateTest);
    defineReflectiveTests(MakeGetxStatePrivateTest);
  });
}

@reflectiveTest
class GetxStateMustBePrivateTest extends RxgetRuleTest {
  @override
  AbstractAnalysisRule createRule() => GetxStateMustBePrivate();

  void test_metadata() {
    final rule = GetxStateMustBePrivate();
    expect(rule.name, 'getx_state_must_be_private');
    expect(rule.diagnosticCode, GetxStateMustBePrivate.code);
    expect(GetxStateMustBePrivate.code.severity, DiagnosticSeverity.WARNING);
    expect(rule.description, GetxStateMustBePrivate.code.problemMessage);
    expect(
      GetxStateMustBePrivate.code.correctionMessage,
      contains('prefixing with "_"'),
    );
  }

  Future<void> test_publicDirectSubclass() async {
    const content = '''
import 'package:rxget/rxget.dart';

class LiftState extends GetxState {}
''';
    // Reported at the class name token only.
    await assertDiagnostics(content, [lintAt(content, 'LiftState')]);
    expect(
      ruleDiagnostics.single.message,
      contains('Classes extending GetxState must be private'),
    );
  }

  Future<void> test_publicIndirectSubclass() async {
    const content = '''
import 'package:rxget/rxget.dart';

abstract class _Base extends GetxState {}

class ChildState extends _Base {}
''';
    await assertDiagnostics(content, [lintAt(content, 'ChildState')]);
  }

  Future<void> test_noLint_localGetxStateLookalike() async {
    // A class that happens to be called GetxState but is not rxget's.
    await assertNoDiagnostics('''
class GetxState {}

class MyState extends GetxState {}
''');
  }

  Future<void> test_unresolvedSuperclass_matchedByName() async {
    // rxget not imported yet: the written superclass name is used.
    const content = '''
class MyState extends GetxState {}
''';
    await assertDiagnostics(content, [
      error(diag.extendsNonClass, 22, 9),
      lintAt(content, 'MyState'),
    ]);
  }

  Future<void> test_noLint_cyclicHierarchy() async {
    // Malformed code must not hang the analysis server.
    await assertDiagnostics(
      '''
class A extends B {}
class B extends A {}
''',
      [
        error(diag.recursiveInterfaceInheritance, 6, 1),
        error(diag.recursiveInterfaceInheritance, 27, 1),
      ],
    );
  }

  Future<void> test_noLint_getxStateFromOtherPackage() async {
    // Only package:rxget counts — not any package whose name contains "rxget".
    await assertNoDiagnostics('''
import 'package:rxget_lookalike/rxget_lookalike.dart';

abstract class _Base extends GetxState {}

class Public extends _Base {}
''');
  }

  Future<void> test_noLint_privateSubclasses() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class _LiftState extends GetxState {}

class _Child extends _LiftState {}
''');
  }

  Future<void> test_noLint_noExtendsClause() async {
    await assertNoDiagnostics('''
import 'package:rxget/rxget.dart';

class PublicThing {}

abstract class Other implements GetxState {}
''');
  }

  Future<void> test_noLint_unrelatedSuperclass() async {
    await assertNoDiagnostics('''
class Base {}

class Public extends Base {}
''');
  }

  Future<void> test_noLint_indirectSubclassOfNonRxgetGetxState() async {
    await assertNoDiagnostics('''
class GetxState {}

class _Base extends GetxState {}

class Public extends _Base {}
''');
  }
}

@reflectiveTest
class MakeGetxStatePrivateTest extends RxgetRuleTest {
  @override
  AbstractAnalysisRule createRule() => GetxStateMustBePrivate();

  Future<void> test_producerProperties() async {
    const content = '''
import 'package:rxget/rxget.dart';

class LiftState extends GetxState {}
''';
    await assertDiagnostics(content, [lintAt(content, 'LiftState')]);
    final producer = await createProducer(
      MakeGetxStatePrivate.new,
      ruleDiagnostics.single,
    );
    // ignore: invalid_use_of_protected_member
    expect(producer.applicability, CorrectionApplicability.singleLocation);
    expect(producer.fixKind!.id, 'rxget_lint.fix.makeGetxStatePrivate');
    expect(
      producer.fixKind!.message,
      'Make GetxState class private by adding "_" prefix',
    );
  }

  Future<void> test_atReportedDiagnostic_prefixesClassName() async {
    // The diagnostic is reported on the class-name token, whose covering node
    // is the ClassDeclaration; the fix renames the declaration.
    const content = '''
import 'package:rxget/rxget.dart';

class LiftState extends GetxState {}
''';
    await assertDiagnostics(content, [lintAt(content, 'LiftState')]);
    final change = await computeFix(
      MakeGetxStatePrivate.new,
      ruleDiagnostics.single,
    );
    final edit = change.edits.single.edits.single;
    expect(edit.offset, content.indexOf('LiftState'));
    expect(edit.length, 'LiftState'.length);
    expect(edit.replacement, '_LiftState');
    expect(
      applyChange(change),
      contains('class _LiftState extends GetxState {}'),
    );
  }

  Future<void> test_onOtherNode_producesNoEdit() async {
    // A selection that is neither a class declaration nor an identifier
    // (here, a string literal) offers no edit.
    const content = '''
import 'package:rxget/rxget.dart';

class _LiftState extends GetxState {
  static const tag = 'lift';
}
''';
    await assertNoDiagnostics(content);
    final change = await computeFixAt(
      MakeGetxStatePrivate.new,
      offset: content.indexOf("'lift'"),
      length: "'lift'".length,
    );
    expect(change.edits, isEmpty);
  }

  Future<void> test_onReference_renamesDeclarationAndReferences() async {
    // Applied from a reference (the class name used as the prefix of a static
    // member access), the fix renames the class everywhere in the library.
    const content = '''
import 'package:rxget/rxget.dart';

class LiftState extends GetxState {
  static const tag = 'lift';
}

final tag = LiftState.tag;
''';
    await assertDiagnostics(content, [
      lint(content.indexOf('LiftState'), 'LiftState'.length),
    ]);
    final change = await computeFix(
      MakeGetxStatePrivate.new,
      ruleDiagnostics.single,
    );
    expect(applyChange(change), '''
import 'package:rxget/rxget.dart';

class _LiftState extends GetxState {
  static const tag = 'lift';
}

final tag = _LiftState.tag;
''');

    final fromReference = await computeFixAt(
      MakeGetxStatePrivate.new,
      offset: content.lastIndexOf('LiftState'),
      length: 'LiftState'.length,
    );
    expect(applyChange(fromReference), applyChange(change));
  }

  Future<void> test_renamesTypeArgumentsConstructorsAndPartFiles() async {
    // The usual controller layout: the state lives in a part file and is
    // referenced from the controller's type argument and constructor call.
    final partPath = convertPath('$testPackageLibPath/counter_state.dart');
    const partContent = '''
part of 'test.dart';

class CounterState extends GetxState {
  CounterState();
  CounterState.named() : this();
}
''';
    newFile(partPath, partContent);
    const content = '''
import 'package:rxget/rxget.dart';

part 'counter_state.dart';

class Controller<T> {}

class CounterController extends Controller<CounterState> {
  final state = CounterState();
  final other = CounterState.named();
  void f(CounterState s) {}
}
''';
    await assertNoDiagnostics(content);
    final change = await computeFixAt(
      MakeGetxStatePrivate.new,
      offset: content.indexOf('CounterState>'),
      length: 'CounterState'.length,
    );
    expect(
      applyChange(change),
      content.replaceAll('CounterState', '_CounterState'),
    );
    expect(
      applyChange(change, path: partPath, content: partContent),
      partContent.replaceAll('CounterState', '_CounterState'),
    );
  }

  Future<void> test_onPrivateSimpleIdentifier_producesNoEdit() async {
    const content = '''
import 'package:rxget/rxget.dart';

class _LiftState extends GetxState {
  static const tag = 'lift';
}

final tag = _LiftState.tag;
''';
    await assertNoDiagnostics(content);
    final change = await computeFixAt(
      MakeGetxStatePrivate.new,
      offset: content.lastIndexOf('_LiftState'),
      length: '_LiftState'.length,
    );
    expect(change.edits, isEmpty);
  }
}
