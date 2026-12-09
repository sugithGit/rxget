import 'package:rxget_annotation/rxget_annotation.dart';
import 'package:test/test.dart';

void main() {
  group('GetxStateAnnotation', () {
    test('getxState constant is a GetxStateAnnotation', () {
      expect(getxState, isA<GetxStateAnnotation>());
    });

    test('constructor is const and canonicalized', () {
      expect(identical(getxState, const GetxStateAnnotation()), isTrue);
    });

    test('can be instantiated at runtime', () {
      // ignore: prefer_const_constructors
      final annotation = GetxStateAnnotation();
      expect(annotation, isA<GetxStateAnnotation>());
      expect(identical(annotation, getxState), isFalse);
    });

    test('is usable as an annotation on a class', () {
      expect(_AnnotatedState().count, 0);
    });
  });

  group('UpdateAnnotation', () {
    test('update constant is an UpdateAnnotation', () {
      expect(update, isA<UpdateAnnotation>());
      expect(update, isNot(isA<GetxStateAnnotation>()));
    });

    test('constructor is const and canonicalized', () {
      expect(identical(update, const UpdateAnnotation()), isTrue);
    });

    test('can be instantiated at runtime', () {
      // ignore: prefer_const_constructors
      final annotation = UpdateAnnotation();
      expect(annotation, isA<UpdateAnnotation>());
      expect(identical(annotation, update), isFalse);
    });

    test('is usable on fields and constructor parameters', () {
      final state = _AnnotatedState(dirty: true);
      expect(state.dirty, isTrue);
    });
  });
}

@getxState
class _AnnotatedState {
  _AnnotatedState({@update this.dirty = false});

  int count = 0;

  @update
  bool dirty;
}
