// Fluxo completo do CLI num projeto falso, rodando o ship como processo (como
// o pipeline faz).
//
// Cada teste roda vários processos ship seguidos: o limite padrão de 30 s
// fica justo em máquina lenta ou ocupada (e no CI).
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:ship/src/version.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const _lockSha = '8a709101a7571e037ca03be0635f3c03ea8699e9';
const _newSha = '1234567890abcdef1234567890abcdef12345678';

const _pubspec = '''
name: demo
description: app de teste
version: 1.0.0+1

environment:
  sdk: ^3.5.0

dependencies:
  flutter:
    sdk: flutter
  provider: ^6.1.0

flutter:
  uses-material-design: true
''';

const _cmake = '''
cmake_minimum_required(VERSION 3.14)
project(demo LANGUAGES CXX)
set(BINARY_NAME "demo")
add_definitions(-DUNICODE -D_UNICODE)
''';

const _mainCpp = '''
#include <flutter/dart_project.h>
#include <windows.h>

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  FlutterWindow window(project);
  if (!window.Create(L"demo", origin, size)) {
    return EXIT_FAILURE;
  }
  return EXIT_SUCCESS;
}
''';

void main() {
  final shipBin = p.absolute('bin', 'ship.dart');
  late Directory dir;

  Future<ProcessResult> ship(List<String> args, {Map<String, String>? env}) =>
      Process.run(Platform.resolvedExecutable, [shipBin, ...args],
          workingDirectory: dir.path,
          environment: env,
          stdoutEncoding: utf8,
          stderrEncoding: utf8);

  String read(String rel) => File(p.join(dir.path, rel)).readAsStringSync();
  bool exists(String rel) => File(p.join(dir.path, rel)).existsSync();

  /// pubspec.lock com o ship vindo do git do kit (ou por path, override).
  void writeLock(
      {String sha = _lockSha, String? ref, bool overridden = false}) {
    final description = overridden
        ? '      path: "../flutter-ship-kit/packages/ship"\n'
            '      relative: true\n'
        : '      path: "packages/ship"\n'
            '      ref: "${ref ?? 'v$kitVersion'}"\n'
            '      resolved-ref: "$sha"\n'
            '      url: "https://github.com/dono/flutter-ship-kit.git"\n';
    File(p.join(dir.path, 'pubspec.lock')).writeAsStringSync('packages:\n'
        '  ship:\n'
        '    dependency: "direct dev"\n'
        '    description:\n'
        '$description'
        '    source: ${overridden ? 'path' : 'git'}\n'
        '    version: "$kitVersion"\n');
  }

  void git(List<String> args) {
    final r = Process.runSync('git', args, workingDirectory: dir.path);
    if (r.exitCode != 0) throw StateError('git ${args.join(' ')}: ${r.stderr}');
  }

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('ship_cli_');
    File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync(_pubspec);
    File(p.join(dir.path, 'windows', 'CMakeLists.txt'))
      ..createSync(recursive: true)
      ..writeAsStringSync(_cmake);
    File(p.join(dir.path, 'windows', 'runner', 'main.cpp'))
      ..createSync(recursive: true)
      ..writeAsStringSync(_mainCpp);
    git(['init', '-q']);
    git(['remote', 'add', 'origin', 'https://github.com/dono/demo.git']);
  });

  tearDownAll(() => dir.delete(recursive: true));

  test('init detecta o projeto e cria o ship.yaml', () async {
    final r = await ship([
      'init',
      '--yes',
      '--name',
      'Demo App',
      '--kit-git',
      'https://github.com/dono/flutter-ship-kit.git',
      '--flutter-version',
      '3.41.4',
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    final yaml = read('ship.yaml');
    expect(yaml, contains('id: com.dono.demo'));
    expect(yaml, contains('binary: demo'));
    expect(yaml, contains('state: provider'));
    expect(yaml, contains('mutex: DemoApp.SingleInstance'));

    // de novo: não mexe
    final again = await ship(['init', '--yes']);
    expect(again.stdout, contains('já existe'));
  });

  test('add release gera e ajusta; rodar de novo não muda nada', () async {
    final dry = await ship(['add', 'release', '--dry-run']);
    expect(dry.stdout, contains('pulado     .github/workflows/release.yml'));
    expect(exists('installer/setup.iss'), isFalse);

    // Sem pubspec.lock: grava o resto, pula só o release.yml e sai com erro.
    final noLock = await ship(['add', 'release']);
    expect(noLock.exitCode, 1);
    expect(noLock.stderr, contains('release.yml não foi gravado'));
    expect(noLock.stderr, contains('flutter pub get'));
    expect(exists('.github/workflows/release.yml'), isFalse);
    expect(exists('installer/setup.iss'), isTrue);
    expect(read('pubspec.yaml'), contains('packages/ship'));

    writeLock();
    final r = await ship(['add', 'release']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    for (final f in [
      '.github/workflows/release.yml',
      'installer/setup.iss',
      'installer/build_installer.ps1',
      'release-notes/_modelo.json',
      'release-notes/README.md',
      'assets/update/public_keys.json',
      '.ship/generated.json',
    ]) {
      expect(exists(f), isTrue, reason: f);
    }
    expect(
        read('.github/workflows/release.yml'),
        contains('dono/flutter-ship-kit/.github/workflows/windows-release.yml'
            '@$_lockSha # v$kitVersion'));
    final iss = read('installer/setup.iss');
    expect(iss, contains('#define AppExeName "demo.exe"'));
    expect(iss, contains('\r\n'));
    expect(
        read('windows/runner/main.cpp'), contains('L"DemoApp.SingleInstance"'));
    expect(read('pubspec.yaml'), contains('assets/update/public_keys.json'));
    expect(read('pubspec.yaml'), contains('packages/ship'));
    expect(read('.gitignore'), contains('/chave-assinatura*.txt'));

    final again = await ship(['add', 'release']);
    expect(again.exitCode, 0);
    expect(again.stdout, isNot(contains('criado')));
    expect(again.stdout, isNot(contains('alterado')));
  });

  test('setup.extra.iss é do projeto: BOM, CRLF, incluído antes do [Code]',
      () async {
    const extraRel = 'installer/setup.extra.iss';
    final extra = File(p.join(dir.path, extraRel));
    final bytes = extra.readAsBytesSync();
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    expect(read(extraRel), contains('\r\n'));
    expect(read(extraRel), contains('Extras do instalador do Demo App'));
    // não é gerado: fora do registro de hashes
    expect(read('.ship/generated.json'), isNot(contains('setup.extra.iss')));

    final iss = read('installer/setup.iss');
    final include = iss.indexOf('#include "setup.extra.iss"');
    expect(include, greaterThan(0));
    expect(include, lessThan(iss.indexOf('\r\n[Code]\r\n')));

    final ok = await ship(['doctor']);
    expect(ok.stdout, contains('extras do instalador em setup.extra.iss'));

    // editado: o add release não toca
    final mine = [
      ...bytes,
      ...utf8.encode('[Icons]\r\nName: "{autodesktop}\\Manual"; '
          'Filename: "{app}\\manual.pdf"\r\n'),
    ];
    extra.writeAsBytesSync(mine);
    final again = await ship(['add', 'release', '--force']);
    expect(again.exitCode, 0);
    expect(extra.readAsBytesSync(), mine);
    expect(again.stdout, isNot(contains('substituído')));

    // sem BOM: aviso
    extra.writeAsBytesSync(mine.sublist(3));
    final noBom = await ship(['doctor']);
    expect(noBom.stdout, contains('setup.extra.iss sem BOM'));

    // apagado: erro (o Inno Setup falharia); o add release recria
    extra.deleteSync();
    final missing = await ship(['doctor']);
    expect(missing.exitCode, 1);
    expect(missing.stdout, contains('installer/setup.extra.iss não existe'));
    await ship(['add', 'release']);
    expect(extra.existsSync(), isTrue);
    extra.writeAsBytesSync(mine);
  });

  test('add updater gera a integração do provider', () async {
    final r = await ship(['add', 'updater']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(read('lib/app_update/app_update.dart'),
        contains("const kUpdateAppId = 'com.dono.demo';"));
    expect(exists('lib/app_update/app_update_provider.dart'), isTrue);
    expect(read('pubspec.yaml'), contains('packages/desktop_updater_flutter'));
    expect(r.stdout, contains('package:demo/app_update/app_update.dart'));
    expect(read('lib/app_update/app_update.dart'),
        contains('criteria: acceptanceCriteria'));
    expect(
        read('lib/app_update/criteria.dart'), contains('// ship:new-criteria'));
    // textos, aparelho e armazenamento: settings.dart (do projeto)
    final core = read('lib/app_update/app_update.dart');
    expect(core, contains("import 'settings.dart';"));
    expect(core, contains('texts: appUpdateTexts(context),'));
    expect(core, contains('device: appUpdateDevice,'));
    expect(core, contains('storage: appUpdateStorage(),'));
    expect(core, isNot(contains('UpdateTexts.pt')));
    expect(read('lib/app_update/settings.dart'),
        contains("UpdateTexts.pt(appName: 'Demo App')"));
    expect(r.stdout, contains('lib/app_update/settings.dart'));
    // aparência: modo default (ship.yaml do init já traz "ui: default")
    expect(read('ship.yaml'), contains('ui: default'));
    expect(read('lib/app_update/update_ui.dart'),
        startsWith('// ship:ui=default'));
    expect(read('lib/app_update/app_update.dart'),
        contains('style: appUpdateStyle(context),'));
    expect(r.stdout, contains('lib/app_update/update_ui.dart (modo default)'));
  });

  test('pubspec do projeto: kit por git no kit.ref, sem desktop_updater direto',
      () async {
    // add release e add updater já rodaram nos testes acima.
    final pubspec = loadYaml(read('pubspec.yaml')) as YamlMap;
    Map<String, Object?> gitOf(String section, String package) {
      final dep = (pubspec[section] as YamlMap)[package];
      expect(dep, isA<YamlMap>(), reason: '$section.$package');
      return Map<String, Object?>.from((dep as YamlMap)['git'] as YamlMap);
    }

    expect(gitOf('dependencies', 'desktop_updater_flutter'), {
      'url': 'https://github.com/dono/flutter-ship-kit.git',
      'path': 'packages/desktop_updater_flutter',
      'ref': 'v$kitVersion',
    });
    expect(gitOf('dev_dependencies', 'ship'), {
      'url': 'https://github.com/dono/flutter-ship-kit.git',
      'path': 'packages/ship',
      'ref': 'v$kitVersion',
    });
    // O motor chega como dependência do desktop_updater_flutter (doc 14).
    for (final section in [
      'dependencies',
      'dev_dependencies',
      'dependency_overrides'
    ]) {
      final deps = pubspec[section];
      if (deps is YamlMap) {
        expect(deps.containsKey('desktop_updater'), isFalse, reason: section);
      }
    }

    // Rodar de novo não acrescenta nada.
    final before = read('pubspec.yaml');
    await ship(['add', 'release']);
    await ship(['add', 'updater']);
    expect(read('pubspec.yaml'), before);
  });

  test('add criterion insere acima da marca; recusa repetido e id inválido',
      () async {
    const id = "id: 'impressora_livre'";
    final dry =
        await ship(['add', 'criterion', 'impressora_livre', '--dry-run']);
    expect(dry.exitCode, 0, reason: '${dry.stdout}${dry.stderr}');
    expect(read('lib/app_update/criteria.dart'), isNot(contains(id)));

    // o exemplo comentado (queue_empty) não conta como repetido
    final r = await ship([
      'add',
      'criterion',
      'impressora_livre',
      '--label',
      "Impressora d'etiquetas livre"
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    final second = await ship(['add', 'criterion', 'queue_empty']);
    expect(second.exitCode, 0, reason: '${second.stdout}${second.stderr}');
    final text = read('lib/app_update/criteria.dart');
    expect(text, contains(id));
    expect(text, contains(r"label: 'Impressora d\'etiquetas livre'"));
    expect(text.indexOf(id),
        lessThan(text.indexOf("  UpdateCriterion(\n    id: 'queue_empty'")));
    expect(text.indexOf(id), lessThan(text.indexOf('// ship:new-criteria')));

    final again = await ship(['add', 'criterion', 'impressora_livre']);
    expect(again.exitCode, 1);
    expect(again.stderr, contains('já existe'));

    final bad = await ship(['add', 'criterion', 'Fila-Vazia']);
    expect(bad.exitCode, 64);

    // o add updater de novo não mexe no criteria.dart nem no settings.dart
    const ajustesRel = 'lib/app_update/settings.dart';
    final ajustes = read(ajustesRel).replaceFirst(
        "UpdateTexts.pt(appName: 'Demo App')",
        "UpdateTexts.en(appName: 'Demo App')");
    File(p.join(dir.path, ajustesRel)).writeAsStringSync(ajustes);
    final upd = await ship(['add', 'updater', '--force']);
    expect(upd.exitCode, 0);
    expect(read('lib/app_update/criteria.dart'), contains(id));
    expect(read(ajustesRel), ajustes);
    expect(upd.stdout, isNot(contains('substituído')));
  });

  test('update_ui.dart é do projeto; troca de modo grava exemplo e avisa',
      () async {
    const uiRel = 'lib/app_update/update_ui.dart';
    const exampleRel = 'lib/app_update/update_ui_custom_example.dart';
    final ui = File(p.join(dir.path, uiRel));
    ui.writeAsStringSync('${ui.readAsStringSync()}\n// minha cor\n');

    final force = await ship(['add', 'updater', '--force']);
    expect(force.exitCode, 0, reason: '${force.stdout}${force.stderr}');
    expect(read(uiRel), contains('// minha cor'));

    final yaml = File(p.join(dir.path, 'ship.yaml'));
    final original = yaml.readAsStringSync();
    yaml.writeAsStringSync(original.replaceFirst('ui: default', 'ui: custom'));
    final r = await ship(['add', 'updater']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(r.stderr, contains('updater.ui mudou de default para custom'));
    expect(
        r.stderr, contains('buildUpdateModal(BuildContext, UpdateModalView)'));
    expect(read(uiRel), startsWith('// ship:ui=default'));
    expect(read(uiRel), contains('// minha cor'));
    expect(read(exampleRel), startsWith('// ship:ui=custom'));
    expect(read('lib/app_update/app_update.dart'),
        contains('modalBuilder: buildUpdateModal,'));

    final doctor = await ship(['doctor']);
    expect(doctor.stdout,
        contains('$uiRel está no modo default, mas updater.ui é custom'));
    expect(doctor.stdout, contains('sobrou o exemplo $exampleRel'));

    // de volta ao default: sem aviso, app_update.dart (não editado) volta
    yaml.writeAsStringSync(original);
    File(p.join(dir.path, exampleRel)).deleteSync();
    final back = await ship(['add', 'updater']);
    expect(back.exitCode, 0, reason: '${back.stdout}${back.stderr}');
    expect(back.stderr, isNot(contains('updater.ui mudou')));
    expect(exists(exampleRel), isFalse);
    expect(read('lib/app_update/app_update.dart'),
        isNot(contains('modalBuilder')));
  });

  test('arquivos gerados apontam para a doc do kit na tag do kit.ref', () {
    const docs = 'https://github.com/dono/flutter-ship-kit/blob/v$kitVersion'
        '/docs';
    expect(read('lib/app_update/app_update.dart'),
        contains('$docs/05-integrar-no-app.md'));
    expect(read('lib/app_update/criteria.dart'),
        contains('$docs/12-criterios-de-aceite.md'));
    expect(read('.github/workflows/release.yml'),
        contains('$docs/06-fazer-release.md'));
    expect(read('installer/setup.extra.iss'),
        contains('$docs/08-referencia-arquivos.md'));
    expect(
        read('release-notes/README.md'), contains('$docs/06-fazer-release.md'));
    for (final rel in [
      'lib/app_update/app_update.dart',
      'lib/app_update/settings.dart',
      'lib/app_update/criteria.dart',
      'lib/app_update/update_ui.dart',
      'ship.yaml',
      '.github/workflows/release.yml',
    ]) {
      expect(read(rel), isNot(contains(' do kit.')), reason: rel);
      expect(read(rel), isNot(contains('@@')), reason: rel);
    }
  });

  test('nomes de até a 0.4.0 e renomeados à mão continuam funcionando',
      () async {
    const folder = 'lib/app_update';
    File file(String name) => File(p.join(dir.path, folder, name));
    final settings = file('settings.dart').readAsStringSync();
    final criteria = file('criteria.dart').readAsStringSync();
    final core = read('$folder/app_update.dart');

    // Projeto da 0.4.0: ajustes.dart, criterios.dart e símbolos antigos.
    file('settings.dart').renameSync(file('ajustes.dart').path);
    file('criteria.dart').deleteSync();
    file('criterios.dart').writeAsStringSync(criteria
        .replaceFirst('final acceptanceCriteria =', 'final criteriosDeAceite =')
        .replaceFirst('final stages =', 'final etapas =')
        .replaceFirst('// ship:new-criteria', '// ship:novos-criterios'));
    final legacy = await ship(['add', 'updater']);
    expect(legacy.exitCode, 0, reason: '${legacy.stdout}${legacy.stderr}');
    final legacyCore = read('$folder/app_update.dart');
    expect(legacyCore, contains("import 'ajustes.dart';"));
    expect(legacyCore, contains("import 'criterios.dart';"));
    expect(legacyCore, contains('criteria: criteriosDeAceite,'));
    expect(legacyCore, contains('steps: etapas,'));
    expect(file('settings.dart').existsSync(), isFalse);
    expect(file('criteria.dart').existsSync(), isFalse);
    expect(legacy.stdout, contains('Nomes antigos em uso'));
    // a marca antiga ainda vale
    final c1 = await ship(['add', 'criterion', 'antigo']);
    expect(c1.exitCode, 0, reason: '${c1.stdout}${c1.stderr}');
    final legacyText = file('criterios.dart').readAsStringSync();
    expect(legacyText.indexOf("id: 'antigo'"),
        lessThan(legacyText.indexOf('// ship:novos-criterios')));
    final legacyDoctor = await ship(['doctor']);
    expect(legacyDoctor.stdout, contains('nomes de até a 0.4.0 em uso'));
    expect(legacyDoctor.stdout, isNot(contains('não usa os nomes do projeto')));

    // Renomeados à mão, sem a marca e com outro nome de etapas.
    file('ajustes.dart').renameSync(file('settings.dart').path);
    file('criterios.dart').deleteSync();
    file('criteria.dart').writeAsStringSync(criteria
        .replaceFirst('final stages =', 'final updateStages =')
        .replaceFirst(RegExp(r'\n  // ship:new-criteria[^\n]*\n'), '\n'));
    final renamedDoctor = await ship(['doctor']);
    expect(renamedDoctor.stdout, contains('não usa os nomes do projeto'));
    final renamed = await ship(['add', 'updater']);
    expect(renamed.exitCode, 0, reason: '${renamed.stdout}${renamed.stderr}');
    expect(read('$folder/app_update.dart'), contains('steps: updateStages,'));
    expect(renamed.stdout, isNot(contains('Nomes antigos em uso')));
    // sem marca: entra antes do "];" da lista
    final c2 = await ship(['add', 'criterion', 'sem_marca']);
    expect(c2.exitCode, 0, reason: '${c2.stdout}${c2.stderr}');
    final text = file('criteria.dart').readAsStringSync();
    final item = text.indexOf("id: 'sem_marca'");
    expect(item, greaterThan(0));
    expect(item, lessThan(text.indexOf('\n];')));
    expect(item, greaterThan(text.indexOf('final acceptanceCriteria')));

    // volta ao estado dos outros testes
    file('settings.dart').writeAsStringSync(settings);
    file('criteria.dart').writeAsStringSync(criteria);
    await ship(['add', 'updater']);
    expect(read('$folder/app_update.dart'), core);
  });

  test('doctor: custom com aparência que ainda vem do kit', () async {
    final yaml = File(p.join(dir.path, 'ship.yaml'));
    final ui = File(p.join(dir.path, 'lib/app_update/update_ui.dart'));
    final savedYaml = yaml.readAsStringSync();
    final savedUi = ui.readAsStringSync();
    yaml.writeAsStringSync(savedYaml.replaceFirst('ui: default', 'ui: custom'));
    ui.writeAsStringSync('// ship:ui=custom\n'
        '// s.icons.of(x) num comentário não conta\n'
        'Widget a(s) => Icon(s.icons.of(k), color: s.tone(t));\n');
    final r = await ship(['doctor']);
    expect(
        r.stdout, contains('modo custom com aparência que ainda vem do kit'));
    expect(r.stdout, contains('ícones do UpdateStyle'));
    expect(r.stdout, contains('cores de tom do UpdateStyle'));
    expect(r.stdout, isNot(contains('pulsar do kit')));
    yaml.writeAsStringSync(savedYaml);
    ui.writeAsStringSync(savedUi);
  });

  test('doctor avisa quando falta o update_ui.dart', () async {
    final ui = File(p.join(dir.path, 'lib/app_update/update_ui.dart'));
    final saved = ui.readAsStringSync();
    ui.deleteSync();
    final r = await ship(['doctor']);
    expect(r.stdout, contains('lib/app_update/update_ui.dart não existe'));
    ui.writeAsStringSync(saved);
  });

  test('doctor avisa kit.ref fora de uma versão do kit', () async {
    final yaml = File(p.join(dir.path, 'ship.yaml'));
    final saved = yaml.readAsStringSync();
    expect(saved, contains('ref: v$kitVersion'));
    final ok = await ship(['doctor']);
    expect(ok.stdout, contains('kit na versão v$kitVersion'));

    yaml.writeAsStringSync(
        saved.replaceFirst('ref: v$kitVersion', 'ref: main'));
    final r = await ship(['doctor']);
    expect(r.stdout, contains('kit.ref "main" não é uma versão do kit'));
    expect(r.stdout, contains('volte para uma tag antes da release'));

    // v0.1.0 nunca foi publicada: erro
    yaml.writeAsStringSync(
        saved.replaceFirst('ref: v$kitVersion', 'ref: v0.1.0'));
    final old = await ship(['doctor']);
    expect(old.exitCode, 1);
    expect(old.stdout, contains('kit.ref "v0.1.0": essa tag nunca foi'));
    yaml.writeAsStringSync(saved);
  });

  test('--version: versão do ship e o kit do projeto (lock)', () async {
    final r = await ship(['--version']);
    expect(r.exitCode, 0);
    final lines = '${r.stdout}'.trim().split(RegExp(r'\r?\n'));
    expect(lines.first, kitVersion);
    expect(lines[1],
        'kit do projeto (pubspec.lock): v$kitVersion, commit 8a70910');
  });

  test('doctor: pacotes do kit fora da tag (path, override, motor direto)',
      () async {
    final pubspec = File(p.join(dir.path, 'pubspec.yaml'));
    final saved = pubspec.readAsStringSync();
    final ok = await ship(['doctor']);
    expect(ok.stdout, contains('pacotes do kit pelo git, no kit.ref'));

    final doc = loadYaml(saved) as YamlMap;
    expect(doc['dependency_overrides'], isNull);
    pubspec.writeAsStringSync('$saved\n'
        'dependency_overrides:\n'
        '  desktop_updater_flutter:\n'
        '    path: ../kit/packages/desktop_updater_flutter\n');
    final over = await ship(['doctor']);
    expect(over.stdout,
        contains('desktop_updater_flutter em dependency_overrides'));
    expect(over.stdout, isNot(contains('pacotes do kit pelo git')));

    pubspec.writeAsStringSync(saved.replaceFirst(
        RegExp(r'  desktop_updater_flutter:\n    git:\n(      .*\n)+'),
        '  desktop_updater_flutter:\n'
        '    path: packages/desktop_updater_flutter\n'
        '  desktop_updater:\n'
        '    path: packages/desktop_updater\n'));
    final copied = await ship(['doctor']);
    expect(
        copied.stdout,
        contains('desktop_updater_flutter por path: '
            '(packages/desktop_updater_flutter) em dependencies'));
    expect(copied.stdout, contains('desktop_updater por path:'));
    expect(copied.stdout, contains('desktop_updater direto nas dependências'));
    pubspec.writeAsStringSync(saved);
  });

  test('doctor: app_update.dart antigo, ajustes.dart e appUpdateTexts.xxx',
      () async {
    const coreRel = 'lib/app_update/app_update.dart';
    const ajustesRel = 'lib/app_update/settings.dart';
    final core = File(p.join(dir.path, coreRel));
    final ajustes = File(p.join(dir.path, ajustesRel));
    final savedCore = core.readAsStringSync();
    final savedAjustes = ajustes.readAsStringSync();
    final ok = await ship(['doctor']);
    expect(
        ok.stdout, contains('textos, aparelho e armazenamento em $ajustesRel'));

    // ajustes.dart apagado: o app não compila
    ajustes.deleteSync();
    final missing = await ship(['doctor']);
    expect(missing.exitCode, 1);
    expect(missing.stdout, contains('$ajustesRel não existe'));
    ajustes.writeAsStringSync(savedAjustes);

    // uso antigo no código do app: erro com o app_update.dart novo
    final tela = File(p.join(dir.path, 'lib/telas/pedido.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync('// tela\n'
          'void f() => aviso(appUpdateTexts.newWorkBlocked);\n');
    final uses = await ship(['doctor']);
    expect(uses.exitCode, 1);
    expect(
        uses.stdout, contains('appUpdateTexts.xxx em lib/telas/pedido.dart:2'));
    expect(uses.stdout, contains('appUpdateTexts(context).xxx'));

    // app_update.dart da 0.2.0 (sem o ajustes.dart): aviso, e o uso antigo
    // ainda compila, então também só avisa
    core.writeAsStringSync(savedCore
        .replaceFirst("import 'settings.dart';\n", '')
        .replaceFirst(
            'texts: appUpdateTexts(context),', 'texts: appUpdateTexts,'));
    final old = await ship(['doctor']);
    expect(old.stdout, contains('app_update.dart de versão antiga do kit'));
    expect(old.stdout, contains('[!]    appUpdateTexts.xxx em'));

    tela.parent.deleteSync(recursive: true);
    core.writeAsStringSync(savedCore);
  });

  test('release.yml preso ao commit do lock: doctor, ci-check e add release',
      () async {
    const wf = '.github/workflows/release.yml';
    final pinned = read(wf);

    // Novo kit no lock (pub get com outra tag), release.yml ainda no antigo.
    writeLock(sha: _newSha, ref: 'v9.9.9');
    final doctor = await ship(['doctor']);
    expect(doctor.exitCode, 1);
    expect(
        doctor.stdout,
        contains('chama o kit no commit 8a70910, mas o pubspec.lock está em '
            '1234567 (v9.9.9)'));
    expect(
        doctor.stdout,
        contains('o pubspec.lock tem o kit em v9.9.9 e o ship.yaml em '
            'v$kitVersion'));
    final ci =
        await ship(['ci-check', '--tag', 'v1.0.0', '--dist-repo', 'd/x']);
    expect(ci.stderr, contains('mas o pubspec.lock está em 1234567'));

    // O comentário vem do lock, junto com o commit (nunca misturados).
    final again = await ship(['add', 'release']);
    expect(again.exitCode, 0, reason: '${again.stdout}${again.stderr}');
    expect(read(wf), contains('@$_newSha # v9.9.9'));

    // Override por path: mantém o commit que já estava e avisa.
    writeLock(overridden: true);
    final over = await ship(['add', 'release']);
    expect(over.exitCode, 0, reason: '${over.stdout}${over.stderr}');
    expect(over.stderr, contains('ship por path (dependency_overrides)'));
    expect(read(wf), contains('@$_newSha # v9.9.9'));
    final overDoctor = await ship(['doctor']);
    expect(overDoctor.stdout, contains('o workflow continua no commit'));

    // Formato antigo (@tag): o doctor acusa.
    File(p.join(dir.path, wf)).writeAsStringSync(
        pinned.replaceFirst('@$_lockSha # v$kitVersion', '@v$kitVersion'));
    writeLock();
    final old = await ship(['doctor']);
    expect(old.stdout, contains('por "@v$kitVersion" (formato antigo)'));

    // De volta ao estado dos outros testes.
    final back = await ship(['add', 'release']);
    expect(back.exitCode, 0, reason: '${back.stdout}${back.stderr}');
    expect(read(wf), pinned);
    final fine = await ship(['doctor']);
    expect(
        fine.stdout,
        contains('workflow preso ao commit do kit do '
            'pubspec.lock (8a70910, v$kitVersion)'));
  });

  test('doctor acusa a falta de chave', () async {
    final r = await ship(['doctor']);
    expect(r.exitCode, 1);
    expect(r.stdout, contains('ship keygen'));
  });

  late String privateKey;
  late String publicKey;

  test('keygen: pública no projeto, privada só no .txt ignorado pelo git',
      () async {
    final r = await ship(['keygen']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    final keys =
        (jsonDecode(read('assets/update/public_keys.json'))['keys'] as List)
            .cast<String>();
    expect(keys, hasLength(1));
    publicKey = keys.single;

    final backup = read('chave-assinatura.local.txt');
    privateKey =
        RegExp(r'PRIVADA[^\n]*\n([A-Za-z0-9+/=]{44})').firstMatch(backup)![1]!;
    expect(backup, contains(publicKey));
    expect('${r.stdout}${r.stderr}', isNot(contains(privateKey)));
    expect('${r.stdout}', contains(publicKey));

    // já tem chave: exige escolher --replace ou --add
    final again = await ship(['keygen']);
    expect(again.exitCode, 1);
    expect(again.stderr, contains('--replace'));
  });

  test('keygen recusa gravar a privada num arquivo que o git veria', () async {
    final r = await ship(['keygen', '--add', '--backup', 'segredo.txt']);
    expect(r.exitCode, 1);
    expect(r.stderr, contains('.gitignore'));
    expect(exists('segredo.txt'), isFalse);
  });

  test('prepare, check-notes, manifest, sign e verify', () async {
    final prep = await ship(['prepare', '1.0.1']);
    expect(prep.exitCode, 0, reason: '${prep.stdout}${prep.stderr}');
    expect(read('pubspec.yaml'), contains('version: 1.0.1+2'));
    expect(exists('release-notes/1.0.1.json'), isTrue);
    // Só Windows: as notas já dizem para onde a versão sai.
    expect((jsonDecode(read('release-notes/1.0.1.json')) as Map)['platforms'],
        ['windows']);
    expect(prep.stdout, contains('platforms: sai para windows\n'));
    expect(prep.stdout, contains('git tag v1.0.1'));

    expect((await ship(['prepare', '1.0.0'])).exitCode, 1); // versão menor

    final notes = await ship(['check-notes', '1.0.1']);
    expect(notes.exitCode, 0, reason: '${notes.stdout}${notes.stderr}');

    File(p.join(dir.path, 'dist', 'DemoApp-Setup-1.0.1.exe'))
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.generate(1000, (i) => i % 256));
    final m = await ship([
      'manifest',
      '--version',
      '1.0.1',
      '--build',
      '2',
      '--installer-x64',
      'dist/DemoApp-Setup-1.0.1.exe',
      '--dist-repo',
      'dono/demo-dist',
    ]);
    expect(m.exitCode, 0, reason: '${m.stdout}${m.stderr}');
    final manifest = jsonDecode(read('dist/version.json'));
    expect(manifest['app_id'], 'com.dono.demo');
    expect(manifest['installers']['x64']['url'],
        'https://github.com/dono/demo-dist/releases/download/v1.0.1/DemoApp-Setup-1.0.1.exe');

    final noKey = await ship(['sign']);
    expect(noKey.exitCode, 1);
    expect(noKey.stderr, contains('UPDATE_SIGNING_KEY ausente'));

    final wrong = await ship(['sign'],
        env: {'UPDATE_SIGNING_KEY': base64.encode(List.filled(32, 7))});
    expect(wrong.exitCode, 1);
    expect(wrong.stderr, contains('NÃO é par'));

    final s = await ship(['sign'], env: {'UPDATE_SIGNING_KEY': privateKey});
    expect(s.exitCode, 0, reason: '${s.stdout}${s.stderr}');
    expect('${s.stdout}${s.stderr}', isNot(contains(privateKey)));
    final v = await ship(['verify']);
    expect(v.exitCode, 0, reason: '${v.stdout}${v.stderr}');

    final pub =
        await ship(['public-key'], env: {'UPDATE_SIGNING_KEY': privateKey});
    expect('${pub.stdout}'.trim(), publicKey);
  });

  test('ensaio: manifest --base-url local e sign --key-file', () async {
    List<String> manifest(String baseUrl) => [
          'manifest',
          '--version',
          '1.0.1',
          '--build',
          '2',
          '--installer-x64',
          'dist/DemoApp-Setup-1.0.1.exe',
          '--base-url',
          baseUrl,
          '--out',
          'dist/ensaio/version.json',
        ];
    final remote = await ship(manifest('https://exemplo.com'));
    expect(remote.exitCode, 1);
    expect(remote.stderr, contains('só aceita endereço local'));

    final m = await ship(manifest('http://127.0.0.1:8787/'));
    expect(m.exitCode, 0, reason: '${m.stdout}${m.stderr}');
    expect(m.stderr, contains('ENSAIO'));
    final json = jsonDecode(read('dist/ensaio/version.json'));
    expect(json['installers']['x64']['url'],
        'http://127.0.0.1:8787/download/v1.0.1/DemoApp-Setup-1.0.1.exe');

    // a chave vem do .txt do keygen, sem UPDATE_SIGNING_KEY
    final s = await ship([
      'sign',
      '--manifest',
      'dist/ensaio/version.json',
      '--key-file',
      'chave-assinatura.local.txt',
    ]);
    expect(s.exitCode, 0, reason: '${s.stdout}${s.stderr}');
    expect('${s.stdout}${s.stderr}', isNot(contains(privateKey)));
    final v = await ship(['verify', '--manifest', 'dist/ensaio/version.json']);
    expect(v.exitCode, 0, reason: '${v.stdout}${v.stderr}');

    final missing = await ship(['sign', '--key-file', 'nao-existe.txt']);
    expect(missing.exitCode, 1);
    expect(missing.stderr, contains('--key-file não existe'));
  });

  test('ci-check: confere e exporta; recusa com tudo listado', () async {
    final outFile = p.join(dir.path, 'gh_output.txt');
    final ok = await ship([
      'ci-check',
      '--tag',
      'v1.0.1',
      '--dist-repo',
      'dono/demo-dist',
      '--github-output',
      outFile,
    ]);
    expect(ok.exitCode, 0, reason: '${ok.stdout}${ok.stderr}');
    final out = File(outFile).readAsStringSync();
    expect(out, contains('version=1.0.1\n'));
    expect(out, contains('build=2\n'));
    expect(out, contains('setup=DemoApp-Setup-1.0.1.exe\n'));

    final bad = await ship(['ci-check', '--tag', 'v1.0.2', '--dist-repo', '']);
    expect(bad.exitCode, 1);
    expect(bad.stderr, contains('diferente do pubspec'));
    expect(bad.stderr, contains('VARIÁVEL'));
    expect(bad.stderr, contains('faltou release-notes/1.0.2.json'));
  });

  test('manifest: histórico das versões anteriores (tags, limite, inválidas)',
      () async {
    void note(String version, String content) =>
        File(p.join(dir.path, 'release-notes', '$version.json'))
            .writeAsStringSync(content);
    String valid(String urgency) => jsonEncode({
          'urgency': urgency,
          'notes': ['nota $urgency'],
          'warnings': [
            {'level': 'check', 'text': 'confira'},
          ],
        });
    note('1.0.0', valid('critical'));
    note('0.9.0', valid('normal'));
    note('0.8.0', '{ quebrado');
    note('0.7.0', valid('altíssima'));
    note('2.0.0', valid('normal')); // preparada para depois: fica de fora

    final args = [
      'manifest',
      '--version',
      '1.0.1',
      '--build',
      '2',
      '--installer-x64',
      'dist/DemoApp-Setup-1.0.1.exe',
      '--dist-repo',
      'dono/demo-dist',
    ];
    List<String> versions() =>
        ((jsonDecode(read('dist/version.json'))['history'] as List?) ??
                const [])
            .map((e) => '${e['version']}')
            .toList();

    // Sem tags: todas as notas anteriores válidas, com aviso.
    var m = await ship(args);
    expect(m.exitCode, 0, reason: '${m.stdout}${m.stderr}');
    expect(versions(), ['1.0.0', '0.9.0']);
    final h = jsonDecode(read('dist/version.json'))['history'] as List;
    expect(h.first['urgency'], 'critical');
    expect(h.first['warnings'], hasLength(1));
    expect(m.stderr, contains('sem tags vX.Y.Z'));
    expect(m.stderr, contains('release-notes/0.8.0.json fora do histórico'));
    expect(m.stderr, contains('release-notes/0.7.0.json fora do histórico'));

    // Nota antiga inválida não recusa a release.
    final ci =
        await ship(['ci-check', '--tag', 'v1.0.1', '--dist-repo', 'd/x']);
    expect(ci.exitCode, 0, reason: '${ci.stdout}${ci.stderr}');
    expect(ci.stderr, contains('0.8.0.json fora do histórico'));

    // Com tags: só o que foi lançado.
    git([
      '-c',
      'user.name=t',
      '-c',
      'user.email=t@t',
      'commit',
      '-q',
      '--allow-empty',
      '-m',
      'x'
    ]);
    git(['tag', 'v1.0.0']);
    m = await ship(args);
    expect(m.exitCode, 0, reason: '${m.stdout}${m.stderr}');
    expect(versions(), ['1.0.0']);
    expect(m.stderr, isNot(contains('sem tags')));

    // notes_history: 0 desliga (o manifesto fica sem o campo).
    final yaml = read('ship.yaml');
    File(p.join(dir.path, 'ship.yaml')).writeAsStringSync(
        yaml.replaceFirst('notes_history: 10', 'notes_history: 0'));
    m = await ship(args);
    expect(m.exitCode, 0, reason: '${m.stdout}${m.stderr}');
    expect(jsonDecode(read('dist/version.json')), isNot(contains('history')));

    File(p.join(dir.path, 'ship.yaml')).writeAsStringSync(yaml);
    git(['tag', '-d', 'v1.0.0']);
    for (final v in ['1.0.0', '0.9.0', '0.8.0', '0.7.0', '2.0.0']) {
      File(p.join(dir.path, 'release-notes', '$v.json')).deleteSync();
    }
  });

  test('doctor passa (com aviso para guardar a chave)', () async {
    final r = await ship(['doctor']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(r.stdout, contains('chave-assinatura.local.txt está no projeto'));
    expect(r.stdout, contains('aparência da atualização: modo default'));
  });

  test('editar um gerado: o doctor avisa e o ship substitui, sem .bak',
      () async {
    const rel = 'installer/build_installer.ps1';
    final f = File(p.join(dir.path, rel));
    final original = f.readAsBytesSync();
    f.writeAsStringSync('${f.readAsStringSync()}\n# minha mudança\n');

    final doctor = await ship(['doctor']);
    expect(doctor.stdout,
        contains('arquivo gerado editado à mão: $rel será substituído'));
    expect(doctor.stdout, contains('"ship add release"'));

    final dry = await ship(['add', 'release', '--dry-run']);
    expect(dry.stdout, contains('~ substituiria $rel (havia edição sua)'));
    expect(dry.stderr, contains('seriam substituídos'));
    expect(f.readAsStringSync(), contains('minha mudança'));

    final r = await ship(['add', 'release', '--force']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(r.stdout, contains('~ substituído $rel (havia edição sua)'));
    expect(r.stderr, contains('--force não é mais necessário'));
    expect(r.stderr, contains('foram substituídos'));
    expect(r.stderr, contains('git diff'));
    expect(f.readAsBytesSync(), original);
    expect(File('${f.path}.bak').existsSync(), isFalse);

    final after = await ship(['doctor']);
    expect(after.stdout, isNot(contains('editado à mão')));
    expect(after.stdout, contains('arquivos gerados sem edição à mão'));
  });

  test('generated.json guarda kit_ref e kit_commit', () {
    final json = jsonDecode(read('.ship/generated.json')) as Map;
    expect(json['kit_ref'], 'v$kitVersion');
    expect(json['kit_commit'], _lockSha);
    expect((json['files'] as Map).keys,
        containsAll(['installer/setup.iss', 'lib/app_update/app_update.dart']));
  });

  test('Android: add release, doctor, ci-check e manifest com o .apk',
      () async {
    void write(String rel, String content) => File(p.join(dir.path, rel))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
    const gradle = '''
android {
    defaultConfig {
        versionCode = flutter.versionCode
    }
    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else signingConfigs.getByName("debug")
        }
    }
}''';
    write('android/app/build.gradle.kts', gradle);
    write('android/app/src/main/AndroidManifest.xml',
        '<manifest><application android:label="demo"/></manifest>');
    write(
        'android/app/src/debug/AndroidManifest.xml',
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <uses-permission android:name="android.permission.INTERNET"/>\n'
            '</manifest>\n');
    final yaml = read('ship.yaml');
    expect(yaml, contains('android:\n'));
    File(p.join(dir.path, 'ship.yaml')).writeAsStringSync(
        yaml.replaceFirst('enabled: false', 'enabled: true'));

    // add release: workflow Windows + Android e HTTP do ensaio só no debug
    final add = await ship(['add', 'release']);
    expect(add.exitCode, 0, reason: '${add.stdout}${add.stderr}');
    expect(read('.github/workflows/release.yml'),
        contains('/.github/workflows/app-release.yml@$_lockSha # v'));
    expect(
        read('.github/workflows/release.yml'),
        contains(
            r'ANDROID_KEYSTORE_BASE64: ${{ secrets.ANDROID_KEYSTORE_BASE64 }}'));
    expect(read('android/app/src/debug/res/xml/network_security_config.xml'),
        contains('<domain includeSubdomains="false">127.0.0.1</domain>'));
    final debug = read('android/app/src/debug/AndroidManifest.xml');
    expect(
        debug,
        contains(
            'android:networkSecurityConfig="@xml/network_security_config"'));
    expect(debug, contains('INTERNET'));
    final again = await ship(['add', 'release']);
    expect(again.stdout,
        contains('= sem mudança android/app/src/debug/AndroidManifest.xml'));

    var doctor = await ship(['doctor']);
    expect(doctor.stdout,
        contains('Android: chave de release pelo key.properties'));
    expect(doctor.stdout, contains('Android: HTTP do ensaio só no debug'));

    // Notas preparadas antes de ligar o Android (["windows"]): o check-notes
    // avisa que a versão não sai para o Android; com as duas, sem aviso.
    final early = await ship(['check-notes', '1.0.1']);
    expect(early.exitCode, 0, reason: '${early.stdout}${early.stderr}');
    expect(early.stderr, contains('esta versão não sai para android'));
    expect(early.stdout, contains('sai para: windows)'));
    final both0 = (jsonDecode(read('release-notes/1.0.1.json')) as Map)
      ..['platforms'] = ['windows', 'android'];
    write('release-notes/1.0.1.json', jsonEncode(both0));
    final ok = await ship(['check-notes', '1.0.1']);
    expect(ok.stderr, isNot(contains('AVISO')));
    expect(ok.stdout, contains('sai para: windows, android)'));

    // ci-check exporta o .apk
    final outFile = p.join(dir.path, 'gh_android.txt');
    final ci = await ship([
      'ci-check',
      '--tag',
      'v1.0.1',
      '--dist-repo',
      'dono/demo-dist',
      '--github-output',
      outFile,
    ]);
    expect(ci.exitCode, 0, reason: '${ci.stdout}${ci.stderr}');
    final out = File(outFile).readAsStringSync();
    expect(out, contains('android=true\n'));
    expect(out, contains('apk=DemoApp-1.0.1.apk\n'));

    expect(out, contains('windows=true\n'));
    expect(out, contains('android_enabled=true\n'));

    // um manifesto por plataforma
    write('dist/DemoApp-1.0.1.apk', 'apk de teste');
    List<String> manifest(List<String> installer) => [
          'manifest',
          '--version',
          '1.0.1',
          '--build',
          '2',
          ...installer,
          '--dist-repo',
          'dono/demo-dist',
        ];
    final both = await ship(manifest([
      '--installer-x64',
      'dist/DemoApp-Setup-1.0.1.exe',
      '--installer-android',
      'dist/DemoApp-1.0.1.apk',
    ]));
    expect(both.exitCode, 1);
    expect(both.stderr, contains('um manifesto por plataforma'));
    final m =
        await ship(manifest(['--installer-android', 'dist/DemoApp-1.0.1.apk']));
    expect(m.exitCode, 0, reason: '${m.stdout}${m.stderr}');
    final installers =
        jsonDecode(read('dist/version-android.json'))['installers'];
    expect(installers.keys, ['android']);
    expect(installers['android']['url'],
        'https://github.com/dono/demo-dist/releases/download/v1.0.1/DemoApp-1.0.1.apk');
    expect(installers['android']['size'], 12);

    // versão só para Windows: o ci-check desliga o Android e o manifesto do
    // Android é recusado
    final notesPath = 'release-notes/1.0.1.json';
    final notes = read(notesPath);
    final windowsOnly = (jsonDecode(notes) as Map<String, dynamic>)
      ..['platforms'] = ['windows'];
    write(notesPath, jsonEncode(windowsOnly));
    File(outFile).writeAsStringSync('');
    final ci2 = await ship([
      'ci-check',
      '--tag',
      'v1.0.1',
      '--dist-repo',
      'dono/demo-dist',
      '--github-output',
      outFile,
    ]);
    expect(ci2.exitCode, 0, reason: '${ci2.stdout}${ci2.stderr}');
    final out2 = File(outFile).readAsStringSync();
    expect(out2, contains('windows=true\n'));
    expect(out2, contains('android=false\n'));
    expect(ci2.stderr, contains('esta versão não sai para android'));
    expect(out2, contains('android_enabled=true\n'));
    expect(out2, contains('apk=\n'));
    final refused =
        await ship(manifest(['--installer-android', 'dist/DemoApp-1.0.1.apk']));
    expect(refused.exitCode, 1);
    expect(refused.stderr, contains('sem "android"'));
    write(notesPath, notes);

    // recusas: versionCode fixo, debug sem key.properties, dois Gradle, HTTP
    write('android/app/build.gradle.kts',
        gradle.replaceFirst('flutter.versionCode', '7'));
    final fixed =
        await ship(['ci-check', '--tag', 'v1.0.1', '--dist-repo', 'd/x']);
    expect(fixed.exitCode, 1);
    expect(fixed.stderr, contains('versionCode fixo (7)'));

    write('android/app/build.gradle', '''
android {
    buildTypes {
        release {
            signingConfig signingConfigs.debug
        }
    }
}''');
    write('android/app/src/main/AndroidManifest.xml',
        '<manifest><application android:usesCleartextTraffic="true"/></manifest>');
    doctor = await ship(['doctor']);
    expect(doctor.exitCode, 1);
    expect(doctor.stdout, contains('dois Gradle em android/app'));
    expect(doctor.stdout, contains('versionCode fixo (7)'));
    expect(doctor.stdout, contains('libera HTTP (usesCleartextTraffic)'));

    // prepare com o Android ligado: notas já com as duas plataformas
    final pubspecBefore = read('pubspec.yaml');
    final prep = await ship(['prepare', '1.0.9']);
    expect(prep.exitCode, 0, reason: '${prep.stdout}${prep.stderr}');
    final prepared = jsonDecode(read('release-notes/1.0.9.json')) as Map;
    expect(prepared['platforms'], ['windows', 'android']);
    expect(prepared.keys.take(2), ['urgency', 'platforms']);
    expect(prep.stdout, contains('platforms: sai para windows e android'));
    File(p.join(dir.path, 'release-notes', '1.0.9.json')).deleteSync();
    File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync(pubspecBefore);

    // volta ao projeto só Windows
    File(p.join(dir.path, 'ship.yaml')).writeAsStringSync(yaml);
    Directory(p.join(dir.path, 'android')).deleteSync(recursive: true);
    File(p.join(dir.path, 'dist', 'DemoApp-1.0.1.apk')).deleteSync();
    final back = await ship(['add', 'release']);
    expect(back.exitCode, 0, reason: '${back.stdout}${back.stderr}');
    expect(read('.github/workflows/release.yml'),
        contains('/.github/workflows/windows-release.yml@'));
  });

  test('android-keygen: .jks fora do projeto, key.properties fora do git',
      () async {
    final keytool = _keytool();
    if (keytool == null) {
      markTestSkipped('keytool não encontrado (JAVA_HOME ou PATH)');
      return;
    }
    void write(String rel, String content) => File(p.join(dir.path, rel))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
    final keys = await Directory.systemTemp.createTemp('ship_keys_');
    addTearDown(() async {
      await keys.delete(recursive: true);
      final android = Directory(p.join(dir.path, 'android'));
      if (android.existsSync()) android.deleteSync(recursive: true);
    });
    final jks = p.join(keys.path, 'demo-release.jks');
    const password = 'senha-de-teste-123';
    Future<ProcessResult> keygen(List<String> extra, {String pw = password}) =>
        ship(['android-keygen', '--keystore', jks, ...extra],
            env: {'ANDROID_KEYSTORE_PASSWORD': pw});

    // sem a pasta android
    var r = await keygen([]);
    expect(r.exitCode, 1);
    expect(r.stderr, contains('não tem a pasta android'));

    // key.properties precisa estar no .gitignore
    write('android/app/build.gradle.kts', 'android {}');
    r = await keygen([]);
    expect(r.exitCode, 1);
    expect(r.stderr, contains('NÃO está no .gitignore'));
    write('android/.gitignore', 'key.properties\n');

    // .jks dentro do projeto, senha fraca
    r = await ship(['android-keygen', '--keystore', 'chaves/x.jks'],
        env: {'ANDROID_KEYSTORE_PASSWORD': password});
    expect(r.exitCode, 1);
    expect(r.stderr, contains('dentro do projeto'));
    r = await keygen([], pw: 'curta');
    expect(r.exitCode, 1);
    expect(r.stderr, contains('8 caracteres'));
    r = await keygen([], pw: 'com espaço 123');
    expect(r.exitCode, 1);
    expect(File(jks).existsSync(), isFalse);

    // cria
    r = await keygen([]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(File(jks).existsSync(), isTrue);
    final props = read('android/key.properties');
    expect(props, contains('storeFile=${jks.replaceAll(r'\', '/')}\n'));
    expect(props, contains('keyAlias=release\n'));
    expect(props, contains('storePassword=$password\n'));
    expect('${r.stdout}${r.stderr}', isNot(contains(password)));
    expect(r.stdout, contains('ANDROID_CERT_SHA256'));
    expect(r.stdout, contains('seção 3.2')); // Gradle sem o key.properties

    // a impressão mostrada é a do keytool
    final list = Process.runSync(keytool, [
      '-list',
      '-v',
      '-keystore',
      jks,
      '-alias',
      'release',
      '-storepass:env',
      'PW'
    ], environment: {
      'PW': password
    });
    final sha =
        RegExp(r'SHA256:\s*([0-9A-F:]{95})').firstMatch('${list.stdout}')![1]!;
    expect(r.stdout, contains(sha));

    // nunca troca a chave nem sobrescreve o .jks
    r = await keygen([]);
    expect(r.exitCode, 1);
    expect(r.stderr, contains('já existe'));
    File(p.join(dir.path, 'android', 'key.properties')).deleteSync();
    r = await keygen([]);
    expect(r.exitCode, 1);
    expect(r.stderr, contains('nunca sobrescrevo'));
  });
}

/// keytool do JAVA_HOME ou do PATH; `null` sem Java.
String? _keytool() {
  final exe = Platform.isWindows ? 'keytool.exe' : 'keytool';
  final home = Platform.environment['JAVA_HOME'];
  final dirs = [
    if (home != null) p.join(home, 'bin'),
    ...(Platform.environment['PATH'] ?? '')
        .split(Platform.isWindows ? ';' : ':'),
  ];
  for (final d in dirs) {
    if (d.isEmpty) continue;
    final f = File(p.join(d, exe));
    if (f.existsSync()) return f.path;
  }
  return null;
}
