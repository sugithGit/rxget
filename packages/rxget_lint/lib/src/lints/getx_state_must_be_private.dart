import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

import 'private_rename.dart';
import 'rx_type_checker.dart';

/// Lint rule that enforces classes extending `GetxState` to be private.
///
/// State classes should be private (prefixed with `_`) so they cannot be
/// instantiated or accessed directly outside the controller file. This
/// ensures that all state mutations go through the controller.
///
/// **BAD:**
/// ```dart
/// class LiftState extends GetxState { // public — WARNING
///   final _count = 0.obs;
///   @override
///   void onClose() { _count.close(); }
/// }
/// ```
///
/// **GOOD:**
/// ```dart
/// class _LiftState extends GetxState { // private — OK
///   final _count = 0.obs;
///   @override
///   void onClose() { _count.close(); }
/// }
/// ```
class GetxStateMustBePrivate extends AnalysisRule {
  GetxStateMustBePrivate()
    : super(name: code.name, description: code.problemMessage);

  static const code = LintCode(
    'getx_state_must_be_private',
    'Classes extending GetxState must be private (prefixed with "_"). '
        'State classes should only be accessible within the controller file.',
    correctionMessage:
        'Try making the state class private by prefixing with "_".',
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
    final name = node.namePart.typeName;
    // Name check first: it is free, the supertype walk is not.
    if (name.lexeme.startsWith('_')) return;
    if (isGetxStateSubclass(node)) rule.reportAtToken(name);
  }
}

// ---------------------------------------------------------------------------
// Quick Fix: Make GetxState class private
// ---------------------------------------------------------------------------

/// Renames the reported state class to `_<Name>`, together with every
/// reference to it in the same library (including part files such as the
/// controller's `GetxController<…>` type argument).
class MakeGetxStatePrivate extends ResolvedCorrectionProducer {
  MakeGetxStatePrivate({required super.context});

  static const _fixKind = FixKind(
    'rxget_lint.fix.makeGetxStatePrivate',
    DartFixKindPriority.standard,
    'Make GetxState class private by adding "_" prefix',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final element = _targetClass();
    if (element == null) return;
    await renameToPrivate(builder, library: libraryResult, element: element);
  }

  /// The class to rename: the declaration whose name is selected (that is
  /// where the diagnostic is reported), or the class a selected reference
  /// resolves to.
  ClassElement? _targetClass() {
    // The class-name token is covered by the ClassNamePart node (or by the
    // ClassDeclaration itself, depending on the selection).
    final node = switch (this.node) {
      final ClassNamePart part => part.parent!,
      final other => other,
    };
    final Element? element = switch (node) {
      ClassDeclaration(:final namePart)
          when selectionOffset >= namePart.typeName.offset &&
              selectionEnd <= namePart.typeName.end =>
        node.declaredFragment?.element,
      NamedType() => node.element,
      SimpleIdentifier() => node.element,
      _ => null,
    };
    return element is ClassElement ? element : null;
  }
}
