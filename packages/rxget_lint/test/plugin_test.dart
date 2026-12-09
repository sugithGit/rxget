import 'package:analysis_server_plugin/registry.dart';
import 'package:analysis_server_plugin/src/correction/fix_generators.dart'; // ignore: implementation_imports
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/error/error.dart';
import 'package:rxget_lint/main.dart';
import 'package:rxget_lint/src/lints/avoid_public_rx_declaration.dart';
import 'package:rxget_lint/src/lints/avoid_rx_outside_getx_state.dart';
import 'package:rxget_lint/src/lints/getx_state_must_be_private.dart';
import 'package:test/test.dart';

/// Records everything the plugin registers.
class _RecordingRegistry implements PluginRegistry {
  final warningRules = <AbstractAnalysisRule>[];
  final lintRules = <AbstractAnalysisRule>[];
  final fixes = <DiagnosticCode, List<ProducerGenerator>>{};
  final assists = <ProducerGenerator>[];

  @override
  void registerWarningRule(AbstractAnalysisRule rule) => warningRules.add(rule);

  @override
  void registerLintRule(AbstractAnalysisRule rule) => lintRules.add(rule);

  @override
  void registerFixForRule(DiagnosticCode code, ProducerGenerator generator) =>
      (fixes[code] ??= []).add(generator);

  @override
  void registerAssist(ProducerGenerator generator) => assists.add(generator);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('rxget_lint plugin', () {
    test('is named rxget_lint', () {
      expect(plugin.name, 'rxget_lint');
    });

    test('registers the three rules as warning rules', () {
      final registry = _RecordingRegistry();
      plugin.register(registry);

      expect(registry.warningRules.map((r) => r.runtimeType), [
        GetxStateMustBePrivate,
        AvoidPublicRxDeclaration,
        AvoidRxOutsideGetxState,
      ]);
      expect(registry.warningRules.map((r) => r.name), [
        'getx_state_must_be_private',
        'avoid_public_rx_declaration',
        'avoid_rx_outside_getx_state',
      ]);
      expect(registry.lintRules, isEmpty);
      expect(registry.assists, isEmpty);
    });

    test('registers one quick fix per fixable rule', () {
      final registry = _RecordingRegistry();
      plugin.register(registry);

      expect(
        registry.fixes.keys,
        unorderedEquals([
          GetxStateMustBePrivate.code,
          AvoidPublicRxDeclaration.code,
        ]),
      );
      expect(registry.fixes[GetxStateMustBePrivate.code], [
        MakeGetxStatePrivate.new,
      ]);
      expect(registry.fixes[AvoidPublicRxDeclaration.code], [
        MakeRxVariablePrivate.new,
      ]);
      expect(registry.fixes.containsKey(AvoidRxOutsideGetxState.code), isFalse);
    });
  });
}
