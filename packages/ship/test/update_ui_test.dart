// updater.ui: configuração e modelos do update_ui.dart / app_update.dart.
import 'package:ship/ship.dart';
import 'package:ship/src/commands/setup_commands.dart' show appUpdateValues;
import 'package:ship/src/templates/render.dart';
import 'package:ship/src/templates/update_ui.dart';
import 'package:ship/src/templates/updater.dart';
import 'package:ship/src/updater_names.dart';
import 'package:test/test.dart';

import 'unit_test.dart' show validYaml;

String withUi(String mode) =>
    validYaml.replaceFirst('state: provider', 'state: provider\n  ui: $mode');

void main() {
  group('updater.ui', () {
    test('ausente = default; aceita os três', () {
      expect(ShipConfig.parse(validYaml).ui, 'default');
      for (final mode in updaterUiModes) {
        expect(ShipConfig.parse(withUi(mode)).ui, mode);
      }
    });

    test('valor desconhecido: erro com a lista de valores', () {
      expect(
          () => ShipConfig.parse(withUi('bonito')),
          throwsA(isA<ShipConfigException>().having((e) => e.errors.join(),
              'erros', contains('default | components | custom'))));
    });
  });

  group('modelos', () {
    test('update_ui.dart: 1ª linha marca o modo e o modo é lido de volta', () {
      for (final mode in updaterUiModes) {
        final text = updaterUiTemplates[mode]!;
        expect(text.split('\n').first, '// ship:ui=$mode');
        expect(updateUiModeOf(text), mode);
        expect(text, contains('UpdateStyle appUpdateStyle(BuildContext'));
        expect(text, contains('@@kit_docs@@/13-interface-personalizada.md'));
      }
      expect(updateUiModeOf('// outra coisa\n'), isNull);
      expect(updateUiModeOf('// ship:ui=custom\r\nimport'), 'custom');
    });

    test('components traz cada peça; custom, os três builders', () {
      final components = updaterUiTemplates['components']!;
      for (final part in [
        'button',
        'footerVersion',
        'footerUpdateButton',
        'footerManualCheck',
        'frame',
        'header',
        'versions',
        'releaseNotes',
        'status',
        'checklist',
        'criterion',
        'acknowledge',
        'countdown',
        'restartNotice',
        'actions',
        'line',
        'whatsNewHeader',
      ]) {
        expect(components, contains('$part: ('), reason: part);
      }
      final custom = updaterUiTemplates['custom']!;
      expect(custom, contains('Widget buildUpdateModal(BuildContext'));
      expect(custom, contains('Widget buildWhatsNew(BuildContext'));
      expect(custom, contains('Widget buildUpdateAccess(BuildContext'));
      expect(custom, contains('// TROQUE:'));
      expect(custom, isNot(contains('_ =>'))); // switch sem caso genérico
    });

    test('custom: aparência toda no arquivo; do kit só a barreira', () {
      final custom = updaterUiTemplates['custom']!;
      final code = [
        for (final line in custom.split('\n'))
          if (!line.trimLeft().startsWith('//')) line
      ].join('\n');
      // o mesmo critério do doctor
      for (final use in customKitLookUses.keys) {
        expect(code, isNot(contains(use)), reason: use);
      }
      expect(code, contains('IconData _iconOf(UpdateIconKind kind)'));
      expect(code, contains('Color toneColor(UpdateTone tone)'));
      expect(code, contains('class _Pulse extends StatefulWidget'));
      expect(code, contains('UpdateStyle(barrier: Color(0x99000000))'));
      // default e components continuam com os tokens do kit
      expect(updaterUiTemplates['default'], contains('// barrier:'));
    });

    test('nomes: inglês por padrão; os de até a 0.4.0 são lidos de volta', () {
      final values = appUpdateValues(ShipConfig.parse(validYaml));
      final core = render(updaterCoreTemplate, values);
      expect(core, contains("import 'settings.dart';"));
      expect(core, contains("import 'criteria.dart';"));
      expect(core, contains('criteria: acceptanceCriteria,'));
      expect(core, contains('steps: stages,'));
      final criteria = render(updaterCriteriaTemplate, values);
      expect(criteriaSymbolIn(criteria), 'acceptanceCriteria');
      expect(stepsSymbolIn(criteria), 'stages');
      expect(criteria, contains(criteriaMarker));

      expect(criteriaSymbolIn('final criteriosDeAceite = <UpdateCriterion>['),
          'criteriosDeAceite');
      expect(criteriaSymbolIn('final List<UpdateCriterion> regras = [\n];'),
          'regras');
      expect(
          stepsSymbolIn('final UpdateSteps etapas = UpdateSteps('), 'etapas');
      expect(stepsSymbolIn('const stages = UpdateSteps();'), 'stages');
      // recuado (dentro de exemplo ou função) não conta
      expect(criteriaSymbolIn('  final x = <UpdateCriterion>['), isNull);

      final legacy = render(updaterCoreTemplate,
          appUpdateValues(ShipConfig.parse(validYaml), UpdaterNames.legacy));
      // imports em ordem alfabética com qualquer nome (directives_ordering)
      expect(
          legacy,
          contains(
              "import 'ajustes.dart';\nimport 'criterios.dart';\nimport 'update_ui.dart';"));
      expect(
          core,
          contains(
              "import 'criteria.dart';\nimport 'settings.dart';\nimport 'update_ui.dart';"));
      expect(legacy, contains('criteria: criteriosDeAceite,'));
      expect(UpdaterNames.legacy.usesLegacy, isTrue);
      expect(UpdaterNames.english.usesLegacy, isFalse);
    });

    test('criteriaListEnd: o "];" da lista de critérios', () {
      const text = 'final a = <UpdateCriterion>[\n'
          '  UpdateCriterion(id: "x"),\n'
          '];\n'
          'final b = [\n];\n';
      expect(criteriaListEnd(text), text.indexOf('];'));
      expect(criteriaListEnd('final b = [\n];'), isNull);
    });

    test('kitDocsUrl: GitHub do kit.git, senão o repositório padrão', () {
      expect(kitDocsUrl('https://github.com/dono/kit.git', 'v1.2.3'),
          'https://github.com/dono/kit/blob/v1.2.3/docs');
      expect(kitDocsUrl('https://gitlab.com/dono/kit.git', 'v1.2.3'),
          'https://github.com/pauloRodri29/flutter-ship-kit/blob/v1.2.3/docs');
    });

    test('app_update.dart liga o estilo e os argumentos de cada modo', () {
      String core(String mode) => render(
          updaterCoreTemplate, appUpdateValues(ShipConfig.parse(withUi(mode))));
      for (final mode in updaterUiModes) {
        expect(core(mode), contains("import 'update_ui.dart';"));
        expect(core(mode), contains('style: appUpdateStyle(context),'));
      }
      expect(core('default'), isNot(contains('components:')));
      expect(core('components'), contains('components: appUpdateComponents,'));
      expect(core('custom'), contains('modalBuilder: buildUpdateModal,'));
      expect(core('custom'), contains('whatsNewBuilder: buildWhatsNew,'));
      expect(core('custom'), contains('accessBuilder: buildUpdateAccess,'));
      // update_ui.dart custom de até a 0.5.x: continua com o buildUpdateFooter
      final legacy = render(
          updaterCoreTemplate,
          appUpdateValues(
              ShipConfig.parse(withUi('custom')), UpdaterNames.english, true));
      expect(legacy, contains('footerBuilder: buildUpdateFooter,'));
      expect(legacy, isNot(contains('accessBuilder')));
    });

    test('reconhece o update_ui.dart custom de até a 0.5.x', () {
      const old = 'Widget buildUpdateFooter(BuildContext context, '
          'UpdateFooterView v,\n    {required bool showVersion}) {}';
      expect(usesLegacyFooterBuilder(old), isTrue);
      expect(usesLegacyFooterBuilder(updaterUiTemplates['custom']!), isFalse);
      expect(
          usesLegacyFooterBuilder(
              '$old\nWidget buildUpdateAccess(BuildContext c) {}'),
          isFalse);
      // só declaração no nível de cima (sem recuo), não exemplo comentado
      expect(usesLegacyFooterBuilder('// Widget buildUpdateFooter('), isFalse);
    });

    test('nome do exemplo passa no lint file_names (sem ponto)', () {
      for (final mode in updaterUiModes) {
        final name = updateUiExampleFile(mode);
        expect(name, matches(RegExp(r'^[a-z0-9_]+\.dart$')));
        expect(updateUiExamplePattern.hasMatch(name), isTrue);
      }
      expect(updateUiExamplePattern.hasMatch(updateUiFile), isFalse);
    });
  });
}
