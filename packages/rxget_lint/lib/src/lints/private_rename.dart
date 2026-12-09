import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';

/// Renames [element] to `_<name>` at its declaration and at every reference
/// in [library] (the defining unit and all of its parts).
///
/// A private name is only visible inside its library, so references from
/// other libraries cannot be kept working by a rename; those are left for the
/// user (for an Rx field, the usual answer is a public getter).
///
/// Only runs when the user applies a quick fix, never during analysis.
Future<void> renameToPrivate(
  ChangeBuilder builder, {
  required ResolvedLibraryResult library,
  required Element element,
}) async {
  final name = element.name;
  if (name == null || name.isEmpty || name.startsWith('_')) return;
  final newName = '_$name';

  for (final unit in library.units) {
    final finder = _ReferenceFinder(element.baseElement, name);
    unit.unit.accept(finder);
    if (finder.offsets.isEmpty) continue;

    await builder.addDartFileEdit(unit.path, (builder) {
      for (final offset in finder.offsets) {
        builder.addSimpleReplacement(SourceRange(offset, name.length), newName);
      }
    });
  }
}

/// Collects the offsets of every token in a unit that declares or refers to
/// [target].
class _ReferenceFinder extends RecursiveAstVisitor<void> {
  _ReferenceFinder(this.target, this.name);

  final Element target;
  final String name;

  /// A set, because some names are reachable through more than one node
  /// (e.g. a constructor's type name).
  final offsets = <int>{};

  bool _matches(Element? element) {
    if (element == null) return false;
    final base = element.baseElement;
    if (base == target) return true;
    // `count` in `state.count` resolves to the implicit getter/setter of the
    // field, not to the field itself.
    return base is PropertyAccessorElement &&
        base.variable.baseElement == target;
  }

  void _add(Token token) {
    if (token.lexeme == name) offsets.add(token.offset);
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    if (_matches(node.declaredFragment?.element)) _add(node.namePart.typeName);
    super.visitClassDeclaration(node);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    final typeName = node.typeName;
    if (typeName != null &&
        _matches(node.declaredFragment?.element.enclosingElement)) {
      _add(typeName.token);
    }
    super.visitConstructorDeclaration(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (_matches(node.declaredFragment?.element)) _add(node.name);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitFieldFormalParameter(FieldFormalParameter node) {
    final element = node.declaredFragment?.element;
    if (element is FieldFormalParameterElement && _matches(element.field)) {
      _add(node.name);
    }
    super.visitFieldFormalParameter(node);
  }

  @override
  void visitNamedType(NamedType node) {
    if (_matches(node.element)) _add(node.name);
    super.visitNamedType(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == name && _matches(_referencedElement(node))) {
      _add(node.token);
    }
  }

  /// The element [node] refers to, including the write side of an
  /// assignment, where `SimpleIdentifier.element` is not set.
  static Element? _referencedElement(SimpleIdentifier node) {
    if (node.element case final element?) return element;
    final parent = node.parent;
    final target = switch (parent) {
      PrefixedIdentifier(:final identifier) when identifier == node => parent,
      PropertyAccess(:final propertyName) when propertyName == node => parent,
      _ => node,
    };
    return switch (target.parent) {
      AssignmentExpression(:final leftHandSide, :final writeElement)
          when leftHandSide == target =>
        writeElement,
      PrefixExpression(:final operand, :final writeElement)
          when operand == target =>
        writeElement,
      PostfixExpression(:final operand, :final writeElement)
          when operand == target =>
        writeElement,
      _ => null,
    };
  }
}
