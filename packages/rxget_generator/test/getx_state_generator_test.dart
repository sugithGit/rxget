import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:rxget_generator/builder.dart';
import 'package:rxget_generator/rxget_generator.dart';
import 'package:source_gen/source_gen.dart';
import 'package:test/test.dart';

const _header = '''
import 'package:rxget_annotation/rxget_annotation.dart';

part 'state.g.dart';

''';

/// Runs the real `rxget_state` builder in-process (so the generator code is
/// measured by coverage) over a single library containing [body].
///
/// Returns the generated shared-part content (already `dart format`ted by
/// source_gen), or `null` plus the build errors when generation fails.
Future<({bool succeeded, String? output, String errors})> _build(
  String body,
) async {
  // Make the real `package:rxget_annotation` sources visible to the build.
  final readerWriter = TestReaderWriter(rootPackage: 'pkg');
  await readerWriter.testing.loadIsolateSources();
  final result = await testBuilder(
    rxgetStateBuilder(BuilderOptions.empty),
    {'pkg|lib/state.dart': '$_header$body'},
    rootPackage: 'pkg',
    readerWriter: readerWriter,
    flattenOutput: true,
    onLog: (record) => printOnFailure('$record'),
  );
  final outputId = AssetId('pkg', 'lib/state.rxget_state.g.part');
  final output = readerWriter.testing.exists(outputId)
      ? readerWriter.testing.readString(outputId)
      : null;
  printOnFailure(output ?? '<no output>');
  return (
    succeeded: result.succeeded,
    output: output,
    errors: result.errors.join('\n'),
  );
}

/// Resolves [body] and invokes the generator directly on the element named
/// [elementName], so thrown errors can be inspected as objects.
Future<String> _generateFor(String body, String elementName) {
  return resolveSource(
    '$_header$body',
    (resolver) async {
      final library = await resolver.libraryFor(
        AssetId('pkg', 'lib/state.dart'),
      );
      final Element element =
          library.getClass(elementName) ??
          library.getTopLevelVariable(elementName)!;
      return const GetxStateGenerator().generateForAnnotatedElement(
        element,
        ConstantReader(null),
        _FakeBuildStep(),
      );
    },
    inputId: AssetId('pkg', 'lib/state.dart'),
    readAllSourcesFromFilesystem: true,
  );
}

/// The generator never touches the [BuildStep]; any use would fail loudly.
class _FakeBuildStep implements BuildStep {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('BuildStep.${invocation.memberName}');
}

Matcher _invalidSource({
  required String message,
  required String todo,
  required String elementName,
}) => isA<InvalidGenerationSourceError>()
    .having((e) => e.message, 'message', message)
    .having((e) => e.todo, 'todo', todo)
    .having((e) => e.element?.name, 'element.name', elementName);

void main() {
  group('GetxStateGenerator', () {
    test('exposes typeChecker and throwOnUnresolved from the base class', () {
      const generator = GetxStateGenerator();
      expect(generator.throwOnUnresolved, isTrue);
      expect(generator.typeChecker.toString(), contains('GetxStateAnnotation'));
      expect(
        const GetxStateGenerator(throwOnUnresolved: false).throwOnUnresolved,
        isFalse,
      );
    });

    test('generates a full GetxState for a basic class', () async {
      final result = await _build('''
@getxState
class CounterState {
  CounterState({this.count = 0, required this.title});
  int count;
  String title;
}
''');
      expect(result.succeeded, isTrue, reason: result.errors);
      expect(
        result.output,
        endsWith('''
class _CounterState extends GetxState {
  _CounterState({int count = 0, required String title})
    : _count = Rx<int>(count),
      _title = Rx<String>(title);

  // --- Reactive fields ---

  final Rx<int> _count;
  int get count => _count.value;
  set count(int value) => _count.value = value;

  final Rx<String> _title;
  String get title => _title.value;
  set title(String value) => _title.value = value;

  // --- Lifecycle ---

  @override
  void onClose() {
    _count.close();
    _title.close();
  }
}
'''),
      );
      expect(result.output, isNot(contains('Update fields')));
    });

    test('nullable, collection, generic and function types', () async {
      final result = await _build('''
@getxState
class DataState<T> {
  DataState({
    this.name,
    this.items = const [],
    this.scores = const {},
    this.tags = const {},
    this.maybeItems,
    this.maybeScores,
    this.maybeTags,
    this.raw,
    this.callback,
  });
  String? name;
  List<String> items;
  Map<String, int> scores;
  Set<int> tags;
  List<double>? maybeItems;
  Map<String, bool>? maybeScores;
  Set<String>? maybeTags;
  T? raw;
  void Function()? callback;
}
''');
      expect(result.succeeded, isTrue, reason: result.errors);
      final out = result.output!;
      expect(out, contains('String? name,'));
      expect(out, contains('List<String> items = const [],'));
      expect(out, contains('Map<String, int> scores = const {},'));
      expect(out, contains('Set<int> tags = const {},'));
      expect(out, contains('_name = Rxn<String>(name)'));
      expect(out, contains('_items = RxList<String>(items)'));
      expect(out, contains('_scores = RxMap<String, int>(scores)'));
      expect(out, contains('_tags = RxSet<int>(tags)'));
      expect(out, contains('_maybeItems = Rxn<List<double>>(maybeItems)'));
      expect(
        out,
        contains('_maybeScores = Rxn<Map<String, bool>>(maybeScores)'),
      );
      expect(out, contains('_maybeTags = Rxn<Set<String>>(maybeTags)'));
      // Type parameters / function types are not InterfaceTypes.
      expect(out, contains('_raw = Rxn<T>(raw)'));
      expect(out, contains('_callback = Rxn<void Function()>(callback)'));
      expect(out, contains('final Rxn<String> _name;'));
      expect(out, contains('String? get name => _name.value;'));
      expect(out, contains('set name(String? value) => _name.value = value;'));
      expect(out, contains('final RxList<String> _items;'));
      expect(out, contains('final RxMap<String, int> _scores;'));
      expect(out, contains('final RxSet<int> _tags;'));
      expect(out, contains('final Rxn<List<double>> _maybeItems;'));
      expect(out, contains('final Rxn<Map<String, bool>> _maybeScores;'));
      expect(out, contains('final Rxn<Set<String>> _maybeTags;'));
      expect(out, contains('final Rxn<T> _raw;'));
      for (final name in [
        'name',
        'items',
        'scores',
        'tags',
        'maybeItems',
        'maybeScores',
        'maybeTags',
        'raw',
        'callback',
      ]) {
        expect(out, contains('_$name.close();'));
      }
    });

    test(
      '@update on fields and on constructor params is non-reactive',
      () async {
        final result = await _build('''
@getxState
class LiftState {
  LiftState({
    required this.date,
    this.manual = false,
    @update this.dirty = false,
  });
  DateTime date;
  @update
  bool manual;
  bool dirty;
}
''');
        expect(result.succeeded, isTrue, reason: result.errors);
        expect(
          result.output,
          endsWith('''
class _LiftState extends GetxState {
  _LiftState({required DateTime date, bool manual = false, bool dirty = false})
    : _date = Rx<DateTime>(date),
      _manual = manual,
      _dirty = dirty;

  // --- Reactive fields ---

  final Rx<DateTime> _date;
  DateTime get date => _date.value;
  set date(DateTime value) => _date.value = value;

  // --- Update fields (non-reactive) ---

  bool _manual;
  bool get manual => _manual;
  set manual(bool value) => _manual = value;

  bool _dirty;
  bool get dirty => _dirty;
  set dirty(bool value) => _dirty = value;

  // --- Lifecycle ---

  @override
  void onClose() {
    _date.close();
  }
}
'''),
        );
      },
    );

    test('only @update fields produce no reactive section', () async {
      final result = await _build('''
@getxState
class PureState {
  PureState({this.flag = false});
  @update
  bool flag;
}
''');
      expect(result.succeeded, isTrue, reason: result.errors);
      expect(
        result.output,
        endsWith('''
class _PureState extends GetxState {
  _PureState({bool flag = false}) : _flag = flag;

  // --- Update fields (non-reactive) ---

  bool _flag;
  bool get flag => _flag;
  set flag(bool value) => _flag = value;

  // --- Lifecycle ---

  @override
  void onClose() {}
}
'''),
      );
      expect(result.output, isNot(contains('Reactive fields')));
    });

    test(
      'skips static and synthetic fields; non-param fields are optional',
      () async {
        final result = await _build('''
@getxState
class MixedState {
  MixedState({this.a = 1}) : b = 2;
  static int counter = 0;
  int a;
  int b;
  int get computed => a + b;
}
''');
        expect(result.succeeded, isTrue, reason: result.errors);
        final out = result.output!;
        // `b` is not a constructor parameter: not required, no default.
        expect(
          out,
          contains(
            '_MixedState({int a = 1, int b}) : _a = Rx<int>(a), _b = Rx<int>(b);',
          ),
        );
        expect(out, isNot(contains('counter')));
        expect(out, isNot(contains('computed')));
      },
    );

    test('class without an unnamed constructor', () async {
      final result = await _build('''
@getxState
class NamedCtorState {
  NamedCtorState.create({required this.value, this.other = 3});
  int value;
  @update
  int other;
}
''');
      expect(result.succeeded, isTrue, reason: result.errors);
      final out = result.output!;
      // Only the unnamed constructor is consulted for required/default/@update.
      expect(
        out,
        contains(
          '_NamedCtorState({int value, int other})\n'
          '    : _value = Rx<int>(value),\n'
          '      _other = other;',
        ),
      );
    });

    group('InvalidGenerationSourceError', () {
      test('build fails for a non-class element', () async {
        final result = await _build('''
@getxState
int notAClass = 0;
''');
        expect(result.succeeded, isFalse);
        expect(result.output, isNull);
        expect(
          result.errors,
          contains('@getxState can only be applied to classes.'),
        );
      });

      test('build fails for a class with no instance fields', () async {
        final result = await _build('''
@getxState
class EmptyState {
  static const x = 1;
  int get y => 2;
}
''');
        expect(result.succeeded, isFalse);
        expect(result.output, isNull);
        expect(
          result.errors,
          contains(
            '@getxState class "EmptyState" has no fields to generate '
            'state for.',
          ),
        );
      });

      test(
        'non-class element error carries message, todo and element',
        () async {
          await expectLater(
            _generateFor('@getxState\nint notAClass = 0;\n', 'notAClass'),
            throwsA(
              _invalidSource(
                message: '@getxState can only be applied to classes.',
                todo:
                    'Remove the @getxState annotation from non-class '
                    'elements.',
                elementName: 'notAClass',
              ),
            ),
          );
        },
      );

      test('empty class error carries message, todo and element', () async {
        await expectLater(
          _generateFor('@getxState\nclass EmptyState {}\n', 'EmptyState'),
          throwsA(
            _invalidSource(
              message:
                  '@getxState class "EmptyState" has no fields to '
                  'generate state for.',
              todo: 'Add at least one field to the class.',
              elementName: 'EmptyState',
            ),
          ),
        );
      });
    });

    test('direct invocation returns the unformatted class source', () async {
      final source = await _generateFor(
        '@getxState\nclass S {\n  S({required this.n});\n  int n;\n}\n',
        'S',
      );
      expect(source, startsWith('class _S extends GetxState {\n'));
      expect(source, contains('    required int n,\n'));
      expect(source, contains('  })  : _n = Rx<int>(n)\n;\n'));
      expect(source, endsWith('  }\n}\n'));
    });
  });
}
