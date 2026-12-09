// updater.ui: configuração e modelos do update_ui.dart / app_update.dart.
import 'package:ship/ship.dart';
import 'package:ship/src/commands/setup_commands.dart' show appUpdateValues;
import 'package:ship/src/templates/render.dart';
import 'package:ship/src/templates/update_ui.dart';
import 'package:ship/src/templates/updater.dart';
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
        expect(text, contains('docs/13-interface-personalizada.md'));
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
      expect(custom, contains('Widget buildUpdateFooter(BuildContext'));
      expect(custom, contains('// TROQUE:'));
      expect(custom, isNot(contains('_ =>'))); // switch sem caso genérico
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
      expect(core('custom'), contains('footerBuilder: buildUpdateFooter,'));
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
