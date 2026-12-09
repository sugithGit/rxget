import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

import 'private_rename.dart';
import 'rx_type_checker.dart';

/// Lint rule that warns when Rx variables are declared as public fields
/// inside a [GetxState] subclass.
///
/// All Rx types (`Rx<T>`, `RxInt`, `RxString`, `.obs`, etc.) should be declared
/// as private fields (prefixed with `_`) to prevent external mutation of
/// reactive state. Exposing Rx variables publicly breaks encapsulation and
/// allows any part of the code to mutate reactive state directly.
///
/// **BAD:**
/// ```dart
/// class _MyState extends GetxState {
///   final count = 0.obs;          // public Rx field
///   final name = Rx<String>('');  // public Rx field
/// }
/// ```
///
/// **GOOD:**
/// ```dart
/// class _MyState extends GetxState {
///   final _count = 0.obs;          // private Rx field
///   final _name = Rx<String>('');  // private Rx field
/// }
/// ```
class AvoidPublicRxDeclaration extends AnalysisRule {
  AvoidPublicRxDeclaration()
    : super(name: code.name, description: code.problemMessage);

  static const code = LintCode(
    'avoid_public_rx_declaration',
    'Rx variables must be declared as private (prefixed with "_") inside '
        'GetxState. Exposing Rx fields publicly breaks reactive state '
        'encapsulation.',
    correctionMessage: 'Try making Rx variable private by prefixing with "_".',
    severity: DiagnosticSeverity.WARNING,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addClassDeclaration(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    // One supertype walk per class, not one per field.
    if (!isGetxStateSubclass(node)) return;

    for (final field in instanceFields(node)) {
      for (final variable in field.fields.variables) {
        if (variable.name.lexeme.startsWith('_')) continue;
        if (isRxVariable(variable)) rule.reportAtNode(variable);
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Quick Fix: Make Rx variable private
// ---------------------------------------------------------------------------

/// Renames the reported Rx field to `_<name>`, together with every reference
/// to it in the same library. Readers outside the library then need a public
/// getter, which is the point of the rule.
class MakeRxVariablePrivate extends ResolvedCorrectionProducer {
  MakeRxVariablePrivate({required super.context});

  static const _fixKind = FixKind(
    'rxget_lint.fix.makeRxVariablePrivate',
    DartFixKindPriority.standard,
    'Make Rx variable private by adding "_" prefix',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    // The diagnostic is reported on the VariableDeclaration.
    final node = this.node;
    if (node is! VariableDeclaration) return;
    final element = node.declaredFragment?.element;
    if (element == null) return;
    await renameToPrivate(builder, library: libraryResult, element: element);
  }
}
