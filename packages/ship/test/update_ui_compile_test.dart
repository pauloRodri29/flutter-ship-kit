// Os três modelos de update_ui.dart (com o app_update.dart e o criterios.dart
// de cada modo) passam no `flutter analyze`, com flutter_lints, num projeto
// Flutter de verdade que usa o desktop_updater_flutter deste repositório.
//
// Precisa do Flutter no PATH (pulado sem ele). Usa o cache do pub
// (--offline): rode antes um `flutter pub get` em
// packages/desktop_updater_flutter.
@Tags(['flutter'])
@Timeout(Duration(minutes: 6))
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:ship/ship.dart';
import 'package:ship/src/commands/setup_commands.dart' show appUpdateValues;
import 'package:ship/src/templates/render.dart';
import 'package:ship/src/templates/update_ui.dart';
import 'package:ship/src/templates/updater.dart';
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

void main() {
  final skip = _hasFlutter() ? false : 'Flutter não está no PATH';

  test('os três modos compilam e passam no flutter_lints', () async {
    final kit = p.absolute('..', 'desktop_updater_flutter');
    final dir = await Directory.systemTemp.createTemp('ship_ui_');
    addTearDown(() => dir.delete(recursive: true));
    void write(String rel, String content) => File(p.join(dir.path, rel))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);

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
dev_dependencies:
  flutter_lints: ^6.0.0
''');
    write('analysis_options.yaml',
        'include: package:flutter_lints/flutter.yaml\n');

    for (final mode in updaterUiModes) {
      final c = ShipConfig.parse(validYaml.replaceFirst(
          'state: provider', 'state: provider\n  ui: $mode'));
      write('lib/$mode/app_update.dart',
          render(updaterCoreTemplate, appUpdateValues(c)));
      write('lib/$mode/criterios.dart', updaterCriteriaTemplate);
      write('lib/$mode/$updateUiFile', updaterUiTemplates[mode]!);
      // O exemplo da troca de modo também fica dentro de lib/.
      write(
          'lib/$mode/${updateUiExampleFile(mode)}', updaterUiTemplates[mode]!);
    }

    Future<ProcessResult> flutter(List<String> args) =>
        Process.run('flutter', args,
            workingDirectory: dir.path, runInShell: true);

    final get = await flutter(['pub', 'get', '--offline']);
    expect(get.exitCode, 0, reason: '${get.stdout}${get.stderr}');
    final analyze = await flutter(['analyze']);
    expect(analyze.exitCode, 0, reason: '${analyze.stdout}${analyze.stderr}');
    expect('${analyze.stdout}', contains('No issues found'));
  }, skip: skip);
}
