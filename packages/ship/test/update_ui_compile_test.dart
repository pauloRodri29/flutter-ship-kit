// O que o "ship add updater" gera (app_update.dart, settings.dart,
// criteria.dart, update_ui.dart e o arquivo da gerência de estado) passa no
// `flutter analyze`, com flutter_lints, num projeto Flutter de verdade que
// usa o desktop_updater_flutter deste repositório.
//
// Precisa do Flutter no PATH (pulado sem ele).
// - tag flutter: os três modos de updater.ui, com a gerência none. Usa só o
//   cache do pub (--offline), com o que o desktop_updater_flutter já baixa:
//   rode antes um `flutter pub get` em packages/desktop_updater_flutter.
// - tag flutter-net: provider, getx, bloc e mobx, que baixam pacotes (não
//   estão no cache do CI). Roda no CI (CI=true) ou com SHIP_TEST_NET=1; fora
//   disso fica pulado.
@Timeout(Duration(minutes: 6))
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:ship/ship.dart';
import 'package:ship/src/commands/setup_commands.dart' show appUpdateValues;
import 'package:ship/src/templates/render.dart';
import 'package:ship/src/templates/update_ui.dart';
import 'package:ship/src/templates/updater.dart';
import 'package:ship/src/updater_names.dart';
import 'package:test/test.dart';

import 'unit_test.dart' show validYaml;

bool _hasFlutter() {
  try {
    return Process.runSync('flutter', ['--version'], runInShell: true)
            .exitCode ==
        0;
  } on ProcessException {
    return false;
  }
}

bool _netAllowed() {
  final env = Platform.environment;
  return env['CI'] == 'true' || env['SHIP_TEST_NET'] == '1';
}

/// O `flutter` caiu porque outro processo `flutter` segurava um arquivo do
/// cache do SDK (no Windows, ERROR_SHARING_VIOLATION, errno 32, em
/// bin/cache/engine.realm). Acontece quando testes rodam o Flutter ao mesmo
/// tempo (o `ship add` do cli_test também chama `flutter --version`); não é
/// erro do código gerado, então vale tentar de novo.
bool _cacheLocked(ProcessResult r) {
  final out = '${r.stdout}${r.stderr}';
  return out.contains('errno = 32') && out.contains('cache');
}

/// Versões das gerências de estado no pubspec do projeto de teste.
const _stateVersions = {
  'provider': '^6.1.2',
  'get': '^4.7.2',
  'flutter_bloc': '^9.1.0',
  'mobx': '^2.5.0',
};

/// Monta um projeto com o que o `add updater` gera para cada [ui] (em
/// `lib/<ui>/`) e cada [states] (em `lib/state_<state>/`, modo default) e
/// roda `flutter pub get` + `flutter analyze`.
Future<void> _analyze(
    {required Iterable<String> uis,
    required List<String> states,
    required bool offline}) async {
  final kit = p.absolute('..', 'desktop_updater_flutter');
  final dir = await Directory.systemTemp.createTemp('ship_ui_');
  addTearDown(() => dir.delete(recursive: true));
  void write(String rel, String content) => File(p.join(dir.path, rel))
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  final deps = [
    for (final s in states)
      if (statePackage[s] case final pkg?) '  $pkg: ${_stateVersions[pkg]}',
  ];
  write('pubspec.yaml', '''
name: ui_check
publish_to: none
environment:
  sdk: ^3.5.0
dependencies:
  flutter:
    sdk: flutter
  desktop_updater_flutter:
    path: ${kit.replaceAll(r'\', '/')}
${deps.join('\n')}
dev_dependencies:
  flutter_lints: ^6.0.0
''');
  write(
      'analysis_options.yaml', 'include: package:flutter_lints/flutter.yaml\n');

  void writeUpdater(String folder,
      {required String ui,
      required String state,
      UpdaterNames names = UpdaterNames.english,
      bool legacyFooter = false}) {
    final c = ShipConfig.parse(
        validYaml.replaceFirst('state: provider', 'state: $state\n  ui: $ui'));
    final values = appUpdateValues(c, names, legacyFooter);
    write('lib/$folder/app_update.dart', render(updaterCoreTemplate, values));
    write('lib/$folder/${names.settingsFile}',
        render(updaterSettingsTemplate, values));
    // Projeto de até a 0.4.0: os mesmos critérios, com os nomes antigos.
    write(
        'lib/$folder/${names.criteriaFile}',
        render(updaterCriteriaTemplate, values)
            .replaceFirst(
                'final acceptanceCriteria =', 'final ${names.criteriaSymbol} =')
            .replaceFirst('final stages =', 'final ${names.stepsSymbol} ='));
    var uiText = render(updaterUiTemplates[ui]!, values);
    if (legacyFooter) {
      // update_ui.dart custom de até a 0.5.x: buildUpdateFooter e os tipos
      // UpdateFooter* (apelidos no kit).
      uiText = uiText
          .replaceAll('buildUpdateAccess', 'buildUpdateFooter')
          .replaceAll('UpdateAccess', 'UpdateFooter');
    }
    write('lib/$folder/$updateUiFile', uiText);
    if (updaterStateFileName[state] case final stateFile?) {
      write('lib/$folder/$stateFile',
          render(updaterStateTemplates[state]!, values));
    }
  }

  for (final ui in uis) {
    writeUpdater(ui, ui: ui, state: 'none');
    // O exemplo da troca de modo também fica dentro de lib/.
    write('lib/$ui/${updateUiExampleFile(ui)}',
        render(updaterUiTemplates[ui]!, {'kit_docs': 'https://x/docs'}));
  }
  // Nomes de até a 0.4.0 (ajustes.dart, criteriosDeAceite...) continuam
  // compilando.
  writeUpdater('legacy_names',
      ui: 'default', state: 'none', names: UpdaterNames.legacy);
  // update_ui.dart custom de até a 0.5.x (buildUpdateFooter) continua
  // compilando.
  writeUpdater('legacy_footer',
      ui: 'custom', state: 'none', legacyFooter: true);
  for (final state in states) {
    writeUpdater('state_$state', ui: 'default', state: state);
  }

  Future<ProcessResult> flutter(List<String> args) async {
    for (var attempt = 1;; attempt++) {
      final r = await Process.run('flutter', args,
          workingDirectory: dir.path, runInShell: true);
      if (r.exitCode == 0 || attempt == 3 || !_cacheLocked(r)) return r;
      // Outro `flutter` (de outro teste rodando junto) segurava o cache.
      await Future<void>.delayed(Duration(seconds: 2 * attempt));
    }
  }

  final get = await flutter(['pub', 'get', if (offline) '--offline']);
  expect(get.exitCode, 0, reason: '${get.stdout}${get.stderr}');
  final analyze = await flutter(['analyze']);
  expect(analyze.exitCode, 0, reason: '${analyze.stdout}${analyze.stderr}');
  expect('${analyze.stdout}', contains('No issues found'));
}

void main() {
  final hasFlutter = _hasFlutter();
  final skip = hasFlutter ? false : 'Flutter não está no PATH';

  test('três modos de interface (gerência none) compilam',
      () => _analyze(uis: updaterUiModes, states: const [], offline: true),
      tags: ['flutter'], skip: skip);

  test(
      'gerências provider, getx, bloc e mobx compilam',
      () => _analyze(
          uis: const [],
          states: ['provider', 'getx', 'bloc', 'mobx'],
          offline: false),
      tags: ['flutter-net'],
      skip: !hasFlutter
          ? 'Flutter não está no PATH'
          : _netAllowed()
              ? false
              : 'baixa pacotes: roda no CI ou com SHIP_TEST_NET=1');
}
