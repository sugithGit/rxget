import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

/// Shared detection helpers for the rxget_lint rules.
///
/// Everything here runs inside the analysis server for every class and field
/// in the user's project, so the helpers are written to be cheap and to hold
/// no state:
///
/// * no caches — nothing outlives the call, so the plugin's memory does not
///   grow with the size of the project;
/// * only the superclass chain is walked (`supertype`), never
///   `allSupertypes`, which materialises every interface and mixin;
/// * the cheap `Set<String>` name lookup happens before the library check.

/// Every rxget reactive class name.
///
/// All of them extend `GetListenable`, so a superclass walk that reaches any
/// of these names (declared in `package:rxget`) identifies a reactive type.
const rxTypeNames = <String>{
  'Rx',
  'Rxn',
  'RxBool',
  'RxnBool',
  'RxInt',
  'RxnInt',
  'RxDouble',
  'RxnDouble',
  'RxNum',
  'RxnNum',
  'RxString',
  'RxnString',
  'RxList',
  'RxMap',
  'RxSet',
  'GetListenable',
};

const _getxStateName = 'GetxState';

/// Safety bound for superclass walks. Real hierarchies are a handful of
/// levels deep; this only protects the analysis server from a malformed
/// (cyclic) hierarchy in code that does not compile yet.
const _maxSuperclassDepth = 64;

/// Whether [element] is declared in `package:rxget`.
bool isFromRxget(Element element) {
  final uri = element.library?.uri;
  if (uri == null || !uri.isScheme('package')) return false;
  final segments = uri.pathSegments;
  return segments.isNotEmpty && segments.first == 'rxget';
}

/// Whether [classDecl] extends rxget's `GetxState`, directly or indirectly.
///
/// Only the `extends` chain counts: `implements GetxState` is not a state
/// class. When the superclass does not resolve (for example a missing
/// import), the written name is used instead.
bool isGetxStateSubclass(ClassDeclaration classDecl) {
  final extendsClause = classDecl.extendsClause;
  if (extendsClause == null) return false;

  final superclass = extendsClause.superclass;
  final superElement = superclass.element;
  if (superElement is! InterfaceElement) {
    return superclass.name.lexeme == _getxStateName;
  }

  InterfaceElement? current = superElement;
  for (var depth = 0; current != null && depth < _maxSuperclassDepth; depth++) {
    if (current.name == _getxStateName && isFromRxget(current)) return true;
    current = current.supertype?.element;
  }
  return false;
}

/// Whether [type] is an rxget reactive type or a subclass of one.
bool isRxType(DartType? type) {
  if (type is! InterfaceType) return false;
  InterfaceElement? current = type.element;
  for (var depth = 0; current != null && depth < _maxSuperclassDepth; depth++) {
    if (rxTypeNames.contains(current.name) && isFromRxget(current)) return true;
    current = current.supertype?.element;
  }
  return false;
}

/// Whether [variable] holds an rxget reactive value.
///
/// Resolved types are authoritative: the declared (or inferred) type of the
/// variable and the static type of its initializer. Only when neither
/// resolves — usually because `package:rxget` is not imported yet — does the
/// check fall back to the source text (`.obs`, an `Rx…(…)` call, an `Rx…`
/// type annotation).
bool isRxVariable(VariableDeclaration variable) {
  final declaredType = variable.declaredFragment?.element.type;
  final initializerType = variable.initializer?.staticType;

  if (_isResolved(declaredType) || _isResolved(initializerType)) {
    return isRxType(declaredType) || isRxType(initializerType);
  }
  return _looksLikeRx(variable);
}

bool _isResolved(DartType? type) =>
    type != null && type is! InvalidType && type is! DynamicType;

bool _looksLikeRx(VariableDeclaration variable) {
  final initializer = variable.initializer;
  if (initializer != null &&
      (isObsCall(initializer) || isRxConstructorCall(initializer))) {
    return true;
  }
  final declarationList = variable.parent;
  if (declarationList is VariableDeclarationList) {
    final type = declarationList.type;
    if (type is NamedType && rxTypeNames.contains(type.name.lexeme)) {
      return true;
    }
  }
  return false;
}

/// Whether [expression] is `x.obs` or `x.obs<T>()`.
bool isObsCall(Expression expression) => switch (expression) {
  PropertyAccess(:final propertyName) => propertyName.name == 'obs',
  PrefixedIdentifier(:final identifier) => identifier.name == 'obs',
  MethodInvocation(:final methodName) => methodName.name == 'obs',
  _ => false,
};

/// Whether [expression] is a call to an `Rx…` constructor, such as
/// `Rx<int>(0)` or `RxBool(false)`.
///
/// Unresolved code parses `RxInt(0)` as a [MethodInvocation], so both shapes
/// are accepted.
bool isRxConstructorCall(Expression expression) => switch (expression) {
  InstanceCreationExpression(:final constructorName) => rxTypeNames.contains(
    constructorName.type.name.lexeme,
  ),
  MethodInvocation(:final target, :final methodName) =>
    target == null && rxTypeNames.contains(methodName.name),
  _ => false,
};

/// The non-static fields declared directly in [classDecl].
Iterable<FieldDeclaration> instanceFields(ClassDeclaration classDecl) =>
    classDecl.body.members.whereType<FieldDeclaration>().where(
      (field) => !field.isStatic,
    );
