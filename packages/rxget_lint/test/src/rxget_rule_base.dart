import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer_plugin/protocol/protocol_common.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
// `ExpectedDiagnostic` (the return type of `lint`) is not exported publicly.
// ignore: implementation_imports
import 'package:analyzer_testing/src/analysis_rule/pub_package_resolution.dart'
    show ExpectedDiagnostic;

/// Minimal stand-in for `package:rxget/rxget.dart`.
///
/// The lint rules only care about class names and that the declaring library
/// URI contains `rxget`, so a tiny fake is enough.
const rxgetStub = '''
abstract class GetxState {
  void onClose() {}
}

class GetListenable<T> {
  GetListenable(this.value);
  T value;
  void close() {}
}

class Rx<T> extends GetListenable<T> {
  Rx(super.value);
}

class Rxn<T> extends Rx<T?> {
  Rxn([super.value]);
}

class RxInt extends Rx<int> {
  RxInt(super.value);
}

class RxString extends Rx<String> {
  RxString(super.value);
}

class RxBool extends Rx<bool> {
  RxBool(super.value);
}

class RxList<E> extends Rx<List<E>> {
  RxList(super.value);
}

extension IntObs on int {
  RxInt get obs => RxInt(this);
}

extension StringObs on String {
  RxString get obs => RxString(this);
}

extension ListObs<E> on List<E> {
  RxList<E> get obs => RxList<E>(this);
}
''';

/// A package whose name contains "rxget" but is not rxget. Its classes must
/// not be treated as rxget's.
const rxgetLookalikeStub = '''
abstract class GetxState {}

class RxInt {
  RxInt(this.value);
  int value;
}

extension IntObs on int {
  RxInt get obs => RxInt(this);
}
''';

typedef ProducerFactory =
    ResolvedCorrectionProducer Function({
      required CorrectionProducerContext context,
    });

/// Base class for rxget_lint rule tests: registers [createRule] and makes a
/// fake `package:rxget` available to the code under test.
abstract class RxgetRuleTest extends AnalysisRuleTest {
  AbstractAnalysisRule createRule();

  @override
  void setUp() {
    rule = createRule();
    newPackage('rxget').addFile('lib/rxget.dart', rxgetStub);
    newPackage(
      'rxget_lookalike',
    ).addFile('lib/rxget_lookalike.dart', rxgetLookalikeStub);
    super.setUp();
  }

  /// Returns a [lint] covering the first occurrence of [snippet] in [content].
  ExpectedDiagnostic lintAt(String content, String snippet) {
    final offset = content.indexOf(snippet);
    if (offset < 0) {
      throw ArgumentError('"$snippet" not found in test content');
    }
    if (content.indexOf(snippet, offset + 1) >= 0) {
      throw ArgumentError('"$snippet" is ambiguous in test content');
    }
    return lint(offset, snippet.length);
  }

  /// Creates the producer built by [generator] for [diagnostic] (which must
  /// come from the last resolved test file).
  Future<ResolvedCorrectionProducer> createProducer(
    ProducerFactory generator,
    Diagnostic diagnostic,
  ) => _createProducer(
    generator,
    diagnostic: diagnostic,
    offset: diagnostic.offset,
    length: diagnostic.length,
  );

  /// Runs the quick fix built by [generator] for [diagnostic] and returns the
  /// resulting change.
  Future<SourceChange> computeFix(
    ProducerFactory generator,
    Diagnostic diagnostic,
  ) async => _compute(await createProducer(generator, diagnostic));

  /// Runs the quick fix built by [generator] with an arbitrary selection (no
  /// diagnostic), to exercise the producer's defensive guards.
  Future<SourceChange> computeFixAt(
    ProducerFactory generator, {
    required int offset,
    required int length,
  }) async => _compute(
    await _createProducer(generator, offset: offset, length: length),
  );

  Future<ResolvedCorrectionProducer> _createProducer(
    ProducerFactory generator, {
    Diagnostic? diagnostic,
    required int offset,
    required int length,
  }) async {
    final unitResult = result;
    final libraryResult =
        await unitResult.session.getResolvedLibrary(unitResult.path)
            as ResolvedLibraryResult;
    final context = CorrectionProducerContext.createResolved(
      libraryResult: libraryResult,
      unitResult: unitResult,
      diagnostic: diagnostic,
      selectionOffset: offset,
      selectionLength: length,
    );
    return generator(context: context);
  }

  Future<SourceChange> _compute(ResolvedCorrectionProducer producer) async {
    final builder = ChangeBuilder(session: result.session);
    await producer.compute(builder);
    return builder.sourceChange;
  }

  /// Applies the edits in [change] for [path] (default: the current test
  /// file) to [content] (default: the current test file content).
  String applyChange(SourceChange change, {String? path, String? content}) {
    path ??= result.path;
    var text = content ?? result.content;
    for (final fileEdit in change.edits.where((e) => e.file == path)) {
      text = SourceEdit.applySequence(text, fileEdit.edits);
    }
    return text;
  }

  /// Diagnostics reported by the rule under test in the last resolved file.
  List<Diagnostic> get ruleDiagnostics => result.diagnostics
      .where((d) => d.diagnosticCode.name == rule.name)
      .toList();
}
