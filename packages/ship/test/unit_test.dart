import 'dart:convert';
import 'dart:io';

import 'package:ship/ship.dart';
import 'package:ship/src/commands/setup_commands.dart' show newGuid;
import 'package:test/test.dart';

const validYaml = '''
ship: 1
app:
  name: Demo App
  id: com.example.demo
  binary: demo
  publisher: Exemplo
  data_folder: com.example.demo
windows:
  installer_guid: 2270783E-5F18-45CC-BDB1-486292264365
  mutex: DemoApp.SingleInstance
release:
  flutter_version: 3.41.4
updater:
  state: provider
kit:
  git: https://github.com/dono/flutter-ship-kit.git
  ref: v0.1.0
''';

void main() {
  group('ship.yaml', () {
    test('válido, com padrões', () {
      final c = ShipConfig.parse(validYaml);
      expect(c.appName, 'Demo App');
      expect(c.channel, 'stable');
      expect(c.publicKeys, 'assets/update/public_keys.json');
      expect(c.language, 'brazilianportuguese');
      expect(c.state, 'provider');
      expect(c.setupName('1.2.0'), 'DemoApp-Setup-1.2.0.exe');
    });

    group('kit', () {
      String withRef(String ref) =>
          validYaml.replaceFirst('ref: v0.1.0', 'ref: $ref');

      test('kit.ref aceita tag, branch e commit', () {
        final tag = ShipConfig.parse(withRef('v0.2.0'));
        expect(tag.kitRef, 'v0.2.0');
        expect(tag.kitRefIsRelease, isTrue);
        for (final ref in [
          'main',
          'feature/novo-writer',
          '8a709101a7571e037ca03be0635f3c03ea8699e9',
          'v0.3.0-beta.1',
        ]) {
          final c = ShipConfig.parse(withRef(ref));
          expect(c.kitRef, ref);
          expect(c.kitRefIsRelease, isFalse, reason: ref);
        }
      });

      test('kit.ref com caractere inválido é recusado', () {
        expect(() => ShipConfig.parse(withRef('"v0.2.0; rm -rf"')),
            throwsA(isA<ShipConfigException>()));
      });

      test('sem a seção kit: padrões da versão do ship', () {
        final noKit = validYaml.substring(0, validYaml.indexOf('kit:'));
        final c = ShipConfig.parse(noKit);
        expect(c.kitRef, 'v$kitVersion');
        expect(c.kitGit, kitDefaultGit);
        expect(c.kitRefIsRelease, isTrue);
      });
    });

    test('lista TODOS os erros de uma vez', () {
      final bad = validYaml
          .replaceFirst('com.example.demo\n  binary', 'Com Example\n  binary')
          .replaceFirst('2270783E-5F18', '2270783e-5f18')
          .replaceFirst('state: provider', 'state: redux')
          .replaceFirst('3.41.4', 'stable');
      expect(
          () => ShipConfig.parse(bad),
          throwsA(isA<ShipConfigException>().having(
              (e) => e.errors.length, 'erros', greaterThanOrEqualTo(4))));
    });

    test('caminho fora do projeto é recusado', () {
      final bad = '$validYaml\nrelease:\n  flutter_version: 3.41.4\n'
          '  public_keys: ../segredos/keys.json\n';
      // YAML com chave repetida: o parser recusa, o que também é erro claro.
      expect(() => ShipConfig.parse(bad), throwsA(isA<ShipConfigException>()));
      final traversal = validYaml.replaceFirst('flutter_version: 3.41.4',
          'flutter_version: 3.41.4\n  notes_dir: ../x');
      expect(
          () => ShipConfig.parse(traversal),
          throwsA(isA<ShipConfigException>().having(
              (e) => e.errors.join(), 'erro', contains('release.notes_dir'))));
    });

    test('caminho do Firebase precisa estar em releases/', () {
      String withPath(String v) => validYaml.replaceFirst(
          'flutter_version: 3.41.4',
          "flutter_version: 3.41.4\n  firebase_rtdb_path: '$v'");
      expect(
          ShipConfig.parse(withPath('releases/demo/stable')).firebaseRtdbPath,
          'releases/demo/stable');
      expect(() => ShipConfig.parse(withPath('apps/demo')),
          throwsA(isA<ShipConfigException>()));
    });

    test('formato do arquivo é conferido', () {
      expect(
          () => ShipConfig.parse(validYaml.replaceFirst('ship: 1', 'ship: 2')),
          throwsA(isA<ShipConfigException>()));
    });

    test('GUID gerado é aceito', () {
      final yaml = validYaml.replaceFirst(
          '2270783E-5F18-45CC-BDB1-486292264365', newGuid());
      expect(ShipConfig.parse(yaml).installerGuid, hasLength(36));
    });
  });

  group('remote do GitHub', () {
    test('https e ssh', () {
      expect(parseGitHubRemote('https://github.com/dono/app.git'),
          ('dono', 'app'));
      expect(parseGitHubRemote('git@github.com:dono/app.git'), ('dono', 'app'));
      expect(parseGitHubRemote('https://gitlab.com/dono/app'), (null, null));
    });
  });

  group('projeto', () {
    test('webview_windows transitivo (só no pubspec.lock) também conta', () {
      final dir = Directory.systemTemp.createTempSync('ship_proj_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/pubspec.yaml').writeAsStringSync(
          'name: demo\ndependencies:\n  flutter:\n    sdk: flutter\n');
      expect(ProjectInfo.detect(dir.path).usesWebviewWindows, isFalse);
      File('${dir.path}/pubspec.lock').writeAsStringSync(
          'packages:\n  webview_windows:\n    version: "0.4.0"\n');
      expect(ProjectInfo.detect(dir.path).usesWebviewWindows, isTrue);
      File('${dir.path}/pubspec.lock').writeAsStringSync('packages: [');
      expect(ProjectInfo.detect(dir.path).usesWebviewWindows, isFalse);
    });
  });

  group('patches', () {
    const pubspec = 'name: demo\r\nversion: 1.0.0+3\r\n\r\ndependencies:\r\n'
        '  flutter:\r\n    sdk: flutter\r\n\r\nflutter:\r\n'
        '  uses-material-design: true\r\n';
    final dep = {
      'git': {
        'url': 'https://github.com/d/k.git',
        'path': 'packages/ship',
        'ref': 'v0.1.0'
      }
    };

    test('dependência e asset: aplica uma vez, preserva CRLF', () {
      final a = ensureDependency(pubspec, 'dev_dependencies', 'ship', dep);
      expect(a.changed, isTrue);
      expect(a.text, contains('ship:'));
      expect(a.text.replaceAll('\r\n', ''), isNot(contains('\n')));
      final b = ensureDependency(a.text, 'dev_dependencies', 'ship', dep);
      expect(b.changed, isFalse);

      final c = ensureAsset(a.text, 'assets/update/public_keys.json');
      expect(c.changed, isTrue);
      expect(ensureAsset(c.text, 'assets/update/public_keys.json').changed,
          isFalse);
    });

    test('replace troca o ref do kit', () {
      final a = ensureDependency(pubspec, 'dev_dependencies', 'ship', dep).text;
      final newer = {
        'git': {
          'url': 'https://github.com/d/k.git',
          'path': 'packages/ship',
          'ref': 'v0.2.0'
        }
      };
      final b =
          ensureDependency(a, 'dev_dependencies', 'ship', newer, replace: true);
      expect(b.changed, isTrue);
      expect(b.text, contains('v0.2.0'));
    });

    test('versão', () {
      expect(
          setVersion(pubspec, '1.1.0', 4).text, contains('version: 1.1.0+4'));
    });

    const mainCpp =
        '#include <windows.h>\n\nint APIENTRY wWinMain(_In_ HINSTANCE instance) {\n'
        '  FlutterWindow window(project);\n  if (!window.Create(L"demo", origin, size)) {\n'
        '    return EXIT_FAILURE;\n  }\n}\n';

    test('main.cpp: mutex uma vez; nome diferente só avisa', () {
      final a = patchMainCpp(mainCpp, 'Demo.SingleInstance');
      expect(a.changed, isTrue);
      expect(
          a.text, contains('kSingleInstanceMutex[] = L"Demo.SingleInstance"'));
      expect(a.text, contains('L"FLUTTER_RUNNER_WIN32_WINDOW", L"demo"'));
      expect(a.text.indexOf('CreateMutexW'),
          greaterThan(a.text.indexOf('int APIENTRY wWinMain')));
      expect(patchMainCpp(a.text, 'Demo.SingleInstance').changed, isFalse);
      final other = patchMainCpp(a.text, 'Outro.SingleInstance');
      expect(other.changed, isFalse);
      expect(other.warning, contains('outro nome'));
    });

    test('CMake e .gitignore idempotentes', () {
      const cmake = 'add_definitions(-DUNICODE -D_UNICODE)\nset(X 1)\n';
      final a = patchCmake(cmake);
      expect(a.text,
          contains('_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS'));
      expect(patchCmake(a.text).changed, isFalse);

      final g = patchGitignore('/build/\n');
      expect(g.text, contains('/chave-assinatura*.txt'));
      expect(patchGitignore(g.text).changed, isFalse);
    });
  });

  group('arquivos gerados', () {
    late Directory dir;
    setUp(() async =>
        dir = await Directory.systemTemp.createTemp('ship_writer_'));
    tearDown(() => dir.delete(recursive: true));

    List<String> logs = [];
    GeneratedFiles files({bool dryRun = false, bool force = false}) =>
        GeneratedFiles(dir.path, dryRun: dryRun, force: force, log: logs.add);

    test('cria, atualiza o que não foi editado, mantém o editado', () {
      final w = files()..write('a/x.txt', 'v1');
      w.save();
      expect(File('${dir.path}/a/x.txt').readAsStringSync(), 'v1');

      // modelo mudou, arquivo intacto: atualiza
      final w2 = files();
      expect(w2.write('a/x.txt', 'v2'), WriteResult.updated);
      w2.save();

      // usuário editou: mantém
      File('${dir.path}/a/x.txt').writeAsStringSync('meu');
      final w3 = files();
      expect(w3.write('a/x.txt', 'v3'), WriteResult.skipped);
      expect(File('${dir.path}/a/x.txt').readAsStringSync(), 'meu');

      // --force: sobrescreve com .bak
      final w4 = files(force: true);
      expect(w4.write('a/x.txt', 'v3'), WriteResult.updated);
      expect(File('${dir.path}/a/x.txt.bak').readAsStringSync(), 'meu');
    });

    test('dry-run não grava nada', () {
      final w = files(dryRun: true);
      expect(w.write('x.txt', 'v1'), WriteResult.wouldCreate);
      w.save();
      expect(dir.listSync(), isEmpty);
    });

    test('BOM: exatamente um', () {
      files().write('s.ps1', 'Write-Host "ã"', bom: true);
      final bytes = File('${dir.path}/s.ps1').readAsBytesSync();
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(bytes.sublist(3, 6), isNot([0xEF, 0xBB, 0xBF]));
      expect(utf8.decode(bytes.sublist(3)), 'Write-Host "ã"');
    });

    test('createOnly nunca sobrescreve', () {
      File('${dir.path}/n.json').writeAsStringSync('meu');
      expect(files(force: true).createOnly('n.json', 'modelo'),
          WriteResult.unchanged);
      expect(File('${dir.path}/n.json').readAsStringSync(), 'meu');
    });
  });
}
