import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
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

    test('notes_history: padrão 10, aceita 0 a 50', () {
      expect(ShipConfig.parse(validYaml).notesHistory, 10);
      String withHistory(String v) => validYaml.replaceFirst(
          'flutter_version: 3.41.4',
          'flutter_version: 3.41.4\n  notes_history: $v');
      expect(ShipConfig.parse(withHistory('0')).notesHistory, 0);
      for (final bad in ['-1', '51', 'dez']) {
        expect(
            () => ShipConfig.parse(withHistory(bad)),
            throwsA(isA<ShipConfigException>().having((e) => e.errors.join(),
                'erro', contains('release.notes_history'))));
      }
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

    test('main.cpp: título padrão vira o app.name, nos dois lugares', () {
      final withMutex = patchMainCpp(mainCpp, 'Demo.SingleInstance').text;
      final a = patchWindowTitle(withMutex, 'demo', 'Demo App');
      expect(a.changed, isTrue);
      expect(a.text, contains('window.Create(L"Demo App", origin, size)'));
      expect(a.text, contains('L"FLUTTER_RUNNER_WIN32_WINDOW", L"Demo App"'));
      expect(a.text, isNot(contains('L"demo"')));
      // Idempotente; e o mutex (que lê o título) continua sem mudança.
      expect(patchWindowTitle(a.text, 'demo', 'Demo App').changed, isFalse);
      expect(patchMainCpp(a.text, 'Demo.SingleInstance').changed, isFalse);
      // CRLF preservado.
      final crlfText = withMutex.replaceAll('\n', '\r\n');
      expect(patchWindowTitle(crlfText, 'demo', 'Demo App').text,
          contains('L"Demo App", origin, size)) {\r\n'));
    });

    test('main.cpp: título que você mudou fica; acento vira \\u', () {
      final custom = mainCpp.replaceFirst('L"demo"', 'L"Meu Título"');
      expect(patchWindowTitle(custom, 'demo', 'Demo App').changed, isFalse);
      final a = patchWindowTitle(mainCpp, 'demo', 'Produção "A" \\ B');
      expect(a.text,
          contains(r'window.Create(L"Produ\u00e7\u00e3o \"A\" \\ B", origin'));
      // Nome igual ao executável: nada a fazer.
      expect(patchWindowTitle(mainCpp, 'demo', 'demo').changed, isFalse);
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
    GeneratedFiles files({bool dryRun = false}) => GeneratedFiles(dir.path,
        dryRun: dryRun,
        kitRef: 'v0.3.0',
        kitCommit: '8a709101a7571e037ca03be0635f3c03ea8699e9',
        log: logs.add);
    String x() => File('${dir.path}/a/x.txt').readAsStringSync();

    test('cria, atualiza o que não foi editado, substitui o editado', () {
      final w = files()..write('a/x.txt', 'v1');
      w.save();
      expect(x(), 'v1');

      // modelo igual: nada
      expect(files().write('a/x.txt', 'v1'), WriteResult.unchanged);

      // modelo mudou, arquivo intacto: atualiza
      final w2 = files();
      expect(w2.write('a/x.txt', 'v2'), WriteResult.updated);
      expect(w2.replacedEdits, isEmpty);
      w2.save();

      // usuário editou: substitui e avisa, sem .bak
      File('${dir.path}/a/x.txt').writeAsStringSync('meu');
      logs.clear();
      final w3 = files();
      expect(w3.write('a/x.txt', 'v3'), WriteResult.replaced);
      expect(x(), 'v3');
      expect(w3.replacedEdits, ['a/x.txt']);
      expect(logs.single, contains('~ substituído a/x.txt (havia edição sua)'));
      expect(File('${dir.path}/a/x.txt.bak').existsSync(), isFalse);
      w3.save();

      // registrado de novo: a próxima mudança do modelo é só "atualizado"
      expect(files().write('a/x.txt', 'v4'), WriteResult.updated);
    });

    test('dry-run não grava nada e diz o que substituiria', () {
      final w = files(dryRun: true);
      expect(w.write('x.txt', 'v1'), WriteResult.wouldCreate);
      w.save();
      expect(dir.listSync(), isEmpty);

      files()
        ..write('x.txt', 'v1')
        ..save();
      File('${dir.path}/x.txt').writeAsStringSync('meu');
      logs.clear();
      final dry = files(dryRun: true);
      expect(dry.write('x.txt', 'v2'), WriteResult.wouldReplace);
      expect(dry.replacedEdits, ['x.txt']);
      expect(logs.single, contains('~ substituiria x.txt (havia edição sua)'));
      expect(File('${dir.path}/x.txt').readAsStringSync(), 'meu');
    });

    test('sem registro (ou ilegível): diferente do modelo conta como edição',
        () {
      File('${dir.path}/x.txt').writeAsStringSync('antigo');
      Directory('${dir.path}/.ship').createSync();
      File('${dir.path}/${GeneratedFiles.lockPath}').writeAsStringSync('{');
      expect(files().write('x.txt', 'v1'), WriteResult.replaced);
    });

    test('registro grava hashes, kit_ref e kit_commit', () {
      files()
        ..write('a/x.txt', 'v1')
        ..save();
      final json = jsonDecode(
              File('${dir.path}/${GeneratedFiles.lockPath}').readAsStringSync())
          as Map<String, dynamic>;
      expect(json['kit_ref'], 'v0.3.0');
      expect(json['kit_commit'], '8a709101a7571e037ca03be0635f3c03ea8699e9');
      expect(
          json['files'], {'a/x.txt': GeneratedFiles.hashOf(utf8.encode('v1'))});
      expect(GeneratedFiles.registeredHashes(dir.path).keys, ['a/x.txt']);
    });

    test('fim de linha trocado pelo git (autocrlf) não conta como edição', () {
      files()
        ..write('a.yml', 'x: 1\ny: 2\n')
        ..write('b.iss', 'x\r\ny\r\n')
        ..save();
      // Checkout com core.autocrlf=true: LF vira CRLF; e o contrário.
      File('${dir.path}/a.yml').writeAsStringSync('x: 1\r\ny: 2\r\n');
      File('${dir.path}/b.iss').writeAsStringSync('x\ny\n');
      final registered = GeneratedFiles.registeredHashes(dir.path);
      for (final f in ['a.yml', 'b.iss']) {
        expect(
            GeneratedFiles.matches(
                File('${dir.path}/$f').readAsBytesSync(), registered[f]),
            isTrue,
            reason: f);
      }
      // Mesmo modelo: nada a regravar. Modelo novo: atualiza, não "substitui".
      expect(files().write('a.yml', 'x: 1\ny: 2\n'), WriteResult.unchanged);
      expect(files().write('b.iss', 'x\r\nz\r\n'), WriteResult.updated);
      // CR solto (sem LF) continua contando.
      expect(GeneratedFiles.hashOf(utf8.encode('a\rb')),
          isNot(GeneratedFiles.hashOf(utf8.encode('ab'))));
    });

    test('registro de até a 0.3.0 (hash dos bytes exatos) ainda vale', () {
      final crlf = utf8.encode('x\r\ny\r\n');
      File('${dir.path}/s.iss').writeAsBytesSync(crlf);
      Directory('${dir.path}/.ship').createSync();
      File('${dir.path}/${GeneratedFiles.lockPath}').writeAsStringSync(
          jsonEncode({
        'files': {'s.iss': sha256.convert(crlf).toString()}
      }));
      expect(
          GeneratedFiles.matches(
              crlf, GeneratedFiles.registeredHashes(dir.path)['s.iss']),
          isTrue);
      expect(files().write('s.iss', 'x\r\nz\r\n'), WriteResult.updated);
      expect(GeneratedFiles.matches(crlf, null), isFalse);
    });

    test('BOM: exatamente um', () {
      files().write('s.ps1', 'Write-Host "ã"', bom: true);
      final bytes = File('${dir.path}/s.ps1').readAsBytesSync();
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(bytes.sublist(3, 6), isNot([0xEF, 0xBB, 0xBF]));
      expect(utf8.decode(bytes.sublist(3)), 'Write-Host "ã"');
    });

    test('lockedPackage lê o ship do pubspec.lock (git ou path)', () {
      expect(lockedPackage(dir.path, 'ship'), isNull); // sem lock
      File('${dir.path}/pubspec.lock').writeAsStringSync('''
packages:
  ship:
    dependency: "direct dev"
    description:
      path: "packages/ship"
      ref: "v0.3.0"
      resolved-ref: "8a709101a7571e037ca03be0635f3c03ea8699e9"
      url: "https://github.com/dono/flutter-ship-kit.git"
    source: git
    version: "0.3.0"
  desktop_updater_flutter:
    dependency: "direct overridden"
    description:
      path: "../flutter-ship-kit/packages/desktop_updater_flutter"
      relative: true
    source: path
    version: "0.3.0"
''');
      final ship = lockedPackage(dir.path, 'ship')!;
      expect(ship.source, 'git');
      expect(ship.ref, 'v0.3.0');
      expect(ship.commit, '8a709101a7571e037ca03be0635f3c03ea8699e9');
      final local = lockedPackage(dir.path, 'desktop_updater_flutter')!;
      expect(local.source, 'path');
      expect(local.commit, isNull);
      expect(lockedPackage(dir.path, 'provider'), isNull);
      File('${dir.path}/pubspec.lock').writeAsStringSync('packages: [');
      expect(lockedPackage(dir.path, 'ship'), isNull); // ilegível
    });

    test('createOnly nunca sobrescreve', () {
      File('${dir.path}/n.json').writeAsStringSync('meu');
      expect(files().createOnly('n.json', 'modelo'), WriteResult.unchanged);
      expect(File('${dir.path}/n.json').readAsStringSync(), 'meu');
    });
  });
}
