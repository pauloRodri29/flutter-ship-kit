import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:args/command_runner.dart';
import 'package:pub_semver/pub_semver.dart';

import '../config.dart';
import '../kit_pin.dart';
import '../mobile_build.dart';
import '../patches.dart';
import '../project.dart';
import '../release.dart';
import '../templates/project.dart';
import '../templates/render.dart';
import '../templates/update_ui.dart';
import '../templates/updater.dart';
import '../templates/windows.dart';
import '../updater_names.dart';
import '../version.dart';
import '../writer.dart';
import 'base.dart';

mixin _Writes on ShipCommand {
  void addWriteFlags() {
    argParser
      ..addFlag('dry-run',
          negatable: false, help: 'Mostra o que faria, sem gravar nada.')
      ..addFlag('force',
          negatable: false,
          help: 'Sem efeito: arquivos gerados são sempre substituídos e os '
              'seus nunca são tocados. Aceito para não quebrar scripts.');
  }

  bool get dryRun => argResults!['dry-run'] as bool;

  /// [config]: grava `kit.ref` e o commit do `ship` no lock no registro.
  GeneratedFiles writer([ShipConfig? config]) {
    if (argResults!['force'] as bool) {
      warn('--force não é mais necessário: arquivos gerados são sempre '
          'substituídos, e os seus (ship.yaml, settings.dart, criteria.dart, '
          'update_ui.dart, setup.extra.iss, notas, chaves) nunca são tocados.');
    }
    final locked = lockedPackage(root, 'ship');
    return GeneratedFiles(root,
        dryRun: dryRun,
        kitRef: config?.kitRef ?? '',
        kitCommit: locked?.source == 'git' ? locked?.commit ?? '' : '',
        log: out);
  }

  /// Aviso final quando um gerado editado à mão foi (ou seria) substituído.
  void warnReplaced(GeneratedFiles w) {
    final edited = w.replacedEdits;
    if (edited.isEmpty) return;
    warn('${dryRun ? 'seriam substituídos' : 'foram substituídos'} arquivos '
        'gerados que tinham edição sua: ${edited.join(', ')}. Veja o que '
        '${dryRun ? 'perderia' : 'perdeu'} com "git diff". O que é seu vai '
        'nos arquivos do projeto (settings.dart, criteria.dart, '
        'update_ui.dart, setup.extra.iss) ou no '
        '$configFileName.');
  }

  /// Aplica [patch] em [relative] (arquivo do projeto, fora do registro).
  void applyPatch(String relative, Patch Function(String) patch,
      {bool createIfMissing = false, String initial = ''}) {
    final file = File(path(relative));
    if (!file.existsSync() && !createIfMissing) {
      warn('$relative não existe: pulei');
      return;
    }
    final before = file.existsSync() ? file.readAsStringSync() : initial;
    final result = patch(before);
    if (result.warning != null) warn(result.warning!);
    if (!result.changed) {
      out('  = sem mudança $relative');
      return;
    }
    if (dryRun) {
      out('  ~ alteraria   $relative');
      return;
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(result.text);
    out('  ~ alterado    $relative');
  }

  Map<String, Object> kitDependency(ShipConfig c, String package) => {
        'git': {'url': c.kitGit, 'path': 'packages/$package', 'ref': c.kitRef},
      };
}

/// `ship init` — cria o ship.yaml.
class InitCommand extends ShipCommand with _Writes {
  InitCommand() {
    addWriteFlags();
    argParser
      ..addOption('name', help: 'Nome exibido do app')
      ..addOption('id', help: 'app_id (ex.: com.empresa.app)')
      ..addOption('publisher')
      ..addOption('state', allowed: stateManagers.toList())
      ..addOption('language', allowed: installerLanguages.toList())
      ..addOption('flutter-version')
      ..addOption('kit-git', help: 'URL https do repositório do kit')
      ..addOption('kit-ref', help: 'Tag do kit (padrão: v$kitVersion)')
      ..addFlag('yes',
          abbr: 'y', negatable: false, help: 'Não pergunta: usa os padrões.');
  }
  @override
  final name = 'init';
  @override
  final description = 'Cria o ship.yaml detectando o que der do projeto '
      '(nome, versão, .exe, gerência de estado, Flutter).';

  @override
  Future<int> run() async {
    final project = _detect();
    if (File(path(configFileName)).existsSync()) {
      out('$configFileName já existe: não mexo. Edite à mão e rode '
          '"ship add release" para atualizar os gerados.');
      return 0;
    }
    final interactive = stdin.hasTerminal && !(argResults!['yes'] as bool);

    String ask(String option, String question, String fallback) {
      final given = argResults![option] as String?;
      if (given != null && given.isNotEmpty) return given;
      if (!interactive) return fallback;
      stdout
          .write(fallback.isEmpty ? '$question: ' : '$question [$fallback]: ');
      final answer = stdin.readLineSync(encoding: utf8)?.trim() ?? '';
      return answer.isEmpty ? fallback : answer;
    }

    if (!project.hasWindows) {
      warn('o projeto não tem a pasta windows/. Crie com: '
          'flutter create --platforms=windows .');
    }
    final owner = (project.gitOwner ?? 'example')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    final appName = ask('name', 'Nome do app', project.displayNameGuess);
    final appId = ask('id', 'app_id (NUNCA mude depois)',
        'com.$owner.${project.name.toLowerCase()}');
    final values = {
      'app_name': appName,
      'app_id': appId,
      'binary': project.binaryName ?? project.name,
      'publisher': ask('publisher', 'Publicador', project.gitOwner ?? appName),
      'data_folder': appId,
      'installer_guid': newGuid(),
      'mutex': '${appName.replaceAll(RegExp(r'[^\w.-]'), '')}.SingleInstance',
      'language': ask(
          'language',
          'Idioma do instalador (${installerLanguages.join('|')})',
          'brazilianportuguese'),
      'flutter_version': ask('flutter-version', 'Versão do Flutter no CI',
          _flutterVersion() ?? ''),
      'state': ask('state', 'Gerência de estado (${stateManagers.join('|')})',
          project.stateGuess ?? 'none'),
      'kit_git': ask('kit-git', 'Repositório do kit (https://github.com/...)',
          kitDefaultGit),
      'kit_ref': ask('kit-ref', 'Tag do kit', 'v$kitVersion'),
    };

    values['kit_docs'] = kitDocsUrl(values['kit_git']!, values['kit_ref']!);
    final content = render(shipYamlTemplate, values);
    try {
      ShipConfig.parse(content);
    } on ShipConfigException catch (e) {
      fail('não gravei o $configFileName: ${e.errors.join('; ')}');
    }
    writer().createOnly(configFileName, content);
    out('''

Pronto. Revise o $configFileName (principalmente app.id e windows.installer_guid,
que não podem mudar depois da 1ª release) e siga:
  dart run ship:ship add release    instalador, pipeline e chaves
  dart run ship:ship add updater    integração no app (${values['state']})
  dart run ship:ship keygen         chave de assinatura
  dart run ship:ship doctor         confere tudo''');
    return 0;
  }

  ProjectInfo _detect() {
    try {
      return ProjectInfo.detect(root);
    } on ProjectException catch (e) {
      fail(e.message);
    }
  }

  static String? _flutterVersion() {
    try {
      final r = Process.runSync('flutter', ['--version', '--machine'],
          runInShell: true);
      if (r.exitCode != 0) return null;
      final json =
          jsonDecode('${r.stdout}'.substring('${r.stdout}'.indexOf('{')));
      return json['frameworkVersion'] as String?;
    } catch (_) {
      return null;
    }
  }
}

/// GUID v4 em maiúsculas (AppId do Inno Setup).
String newGuid([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h =
      b.map((x) => x.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// `ship add` — release | updater.
class AddCommand extends Command<int> {
  AddCommand() {
    addSubcommand(AddReleaseCommand());
    addSubcommand(AddUpdaterCommand());
    addSubcommand(AddCriterionCommand());
  }
  @override
  final name = 'add';
  @override
  final description = 'Gera os arquivos de uma parte do kit no projeto.';
}

class AddReleaseCommand extends ShipCommand with _Writes {
  AddReleaseCommand() {
    addWriteFlags();
  }
  @override
  final name = 'release';
  @override
  final description = 'Instalador (Inno Setup), script de build, workflow do '
      'GitHub, notas de versão, arquivo de chaves e ajustes no runner Windows.';

  @override
  Future<int> run() async {
    final c = config;
    final ProjectInfo project;
    try {
      project = ProjectInfo.detect(root);
    } on ProjectException catch (e) {
      fail(e.message);
    }
    final (kitOwner, kitName) = parseGitHubRemote(c.kitGit);
    if (kitOwner == null) {
      fail('kit.git precisa ser um repositório do GitHub (o workflow é '
          'reutilizado de lá): ${c.kitGit}');
    }
    if (project.binaryName != null && project.binaryName != c.binary) {
      warn('app.binary (${c.binary}) diferente do BINARY_NAME do '
          'windows/CMakeLists.txt (${project.binaryName}): o instalador não '
          'vai achar o .exe');
    }

    final values = {
      ...installerValues(c),
      'flutter_version': c.flutterVersion,
      'kit_repo': '$kitOwner/$kitName',
      'kit_ref': c.kitRef,
      'default_branch': _defaultBranch(),
    };

    out('Arquivos:');
    final w = writer(c);
    final pin = _workflowPin(c);
    if (pin == null) {
      out('  - pulado     $releaseWorkflowPath (falta o ship no pubspec.lock)');
    } else {
      // Com Android: o app-release.yml do kit (Windows + Android).
      w.write(
          releaseWorkflowPath,
          render(
              c.androidEnabled
                  ? callerAppWorkflowTemplate
                  : callerWorkflowTemplate,
              {...values, 'kit_sha': pin.sha, 'kit_ref': pin.ref}));
    }
    final android =
        c.androidEnabled && Directory(path('android/app')).existsSync();
    if (c.androidEnabled && !android) {
      warn('android.enabled sem a pasta android/app: crie com "flutter create '
          '--platforms=android ." e rode de novo');
    }
    if (android) {
      w.createOnly(androidDebugNetworkConfigPath, androidDebugNetworkConfig);
    }
    w.write('installer/setup.iss', crlf(render(issTemplate, values)),
        bom: true);
    w.createOnly(
        'installer/$issExtraFile', crlf(render(issExtraTemplate, values)),
        bom: true);
    w.write('installer/build_installer.ps1',
        crlf(render(buildInstallerTemplate, values)),
        bom: true);
    w.createOnly('${c.notesDir}/_modelo.json', releaseNotesModel);
    w.createOnly('${c.notesDir}/README.md', render(releaseNotesReadme, values));
    w.createOnly(c.publicKeys, publicKeysTemplate);
    w.save();

    out('Ajustes no projeto:');
    applyPatch('pubspec.yaml', (s) {
      final dep = ensureDependency(
          s, 'dev_dependencies', 'ship', kitDependency(c, 'ship'),
          replace: true);
      final asset = ensureAsset(dep.text, c.publicKeys);
      return Patch(asset.text, changed: dep.changed || asset.changed);
    });
    applyPatch('windows/runner/main.cpp', (s) {
      final mutex = patchMainCpp(s, c.mutex);
      final title = patchWindowTitle(mutex.text, c.binary, c.appName);
      return Patch(title.text,
          changed: mutex.changed || title.changed, warning: mutex.warning);
    });
    if (project.usesWebviewWindows) {
      applyPatch('windows/CMakeLists.txt', patchCmake);
    }
    applyPatch('.gitignore', patchGitignore, createIfMissing: true);
    if (android) {
      applyPatch(androidDebugManifestPath, (s) {
        final patched = patchDebugManifest(s);
        return Patch(patched ?? s, changed: patched != null);
      },
          createIfMissing: true,
          initial: '<manifest xmlns:android='
              '"http://schemas.android.com/apk/res/android">\n</manifest>\n');
    }

    warnReplaced(w);
    if (pin == null) {
      stderr.writeln('ERRO: $releaseWorkflowPath não foi gravado: ele chama o '
          'workflow do kit no commit do ship do pubspec.lock, e o lock ainda '
          'não tem o ship (vindo do git do kit). Rode "flutter pub get" e '
          'depois "dart run ship:ship add release".');
      return 1;
    }
    out('''

Próximos passos:
  flutter pub get
  dart run ship:ship keygen        gera a chave e grava a pública em ${c.publicKeys}
  configure o GitHub               ${values['kit_docs']}/04-github.md
  dart run ship:ship doctor''');
    return 0;
  }

  /// Commit e tag com que o release.yml chama o workflow do kit: os do ship
  /// no pubspec.lock. Com o ship por path (override de teste), mantém o
  /// commit que já está no release.yml. `null`: não dá para saber.
  ({String sha, String ref})? _workflowPin(ShipConfig c) {
    final locked = lockedPackage(root, 'ship');
    if (locked != null &&
        locked.source == 'git' &&
        isCommitSha(locked.commit)) {
      final ref = locked.ref;
      return (
        sha: locked.commit!,
        ref: ref != null && !isCommitSha(ref) ? ref : c.kitRef
      );
    }
    final current = currentWorkflowPin(root);
    if (locked?.source == 'path' && current != null && current.isCommit) {
      warn('ship por path (dependency_overrides): o $releaseWorkflowPath '
          'continua no commit anterior do kit (${current.target}). Remova o '
          'override antes da release.');
      return (sha: current.target, ref: current.comment ?? c.kitRef);
    }
    return null;
  }

  String _defaultBranch() {
    try {
      final r = Process.runSync(
          'git', ['symbolic-ref', '--short', 'refs/remotes/origin/HEAD'],
          workingDirectory: root);
      final ref = '${r.stdout}'.trim();
      if (r.exitCode == 0 && ref.startsWith('origin/')) return ref.substring(7);
    } on ProcessException {
      // sem git
    }
    return 'main';
  }
}

class AddUpdaterCommand extends ShipCommand with _Writes {
  AddUpdaterCommand() {
    addWriteFlags();
  }
  @override
  final name = 'updater';
  @override
  final description = 'Integração da atualização no app (controlador, modal, '
      'rodapé) para a gerência de estado do ship.yaml.';

  @override
  Future<int> run() async {
    final c = config;
    final ProjectInfo project;
    try {
      project = ProjectInfo.detect(root);
    } on ProjectException catch (e) {
      fail(e.message);
    }
    if (!c.updaterDir.startsWith('lib/')) {
      fail('updater.dir precisa ficar dentro de lib/ (está ${c.updaterDir})');
    }
    final pkg = statePackage[c.state];
    if (pkg != null && !project.dependencies.contains(pkg)) {
      warn('updater.state é ${c.state}, mas o pubspec não tem "$pkg". '
          'Adicione (flutter pub add $pkg) ou mude updater.state.');
    }

    // Nomes que o projeto já tem (em inglês, os antigos em português ou
    // renomeados à mão): o app_update.dart é gerado com eles.
    final names = UpdaterNames.detect(path(c.updaterDir));
    final uiPath = '${c.updaterDir}/$updateUiFile';
    final uiFile = File(path(uiPath));
    final uiContent = uiFile.existsSync() ? uiFile.readAsStringSync() : null;
    final uiMode = uiContent == null ? null : updateUiModeOf(uiContent);
    // update_ui.dart custom de até a 0.5.x: mantém o buildUpdateFooter.
    final legacyFooter = c.ui == 'custom' &&
        uiContent != null &&
        usesLegacyFooterBuilder(uiContent);
    final values = appUpdateValues(c, names, legacyFooter);
    final uiTemplate = render(updaterUiTemplates[c.ui]!, values);

    out('Arquivos:');
    final w = writer(c);
    w.write(
        '${c.updaterDir}/app_update.dart', render(updaterCoreTemplate, values));
    final stateFile = updaterStateFileName[c.state];
    if (stateFile != null) {
      w.write('${c.updaterDir}/$stateFile',
          render(updaterStateTemplates[c.state]!, values));
    }
    // do projeto: criados uma vez, nunca sobrescritos
    w.createOnly('${c.updaterDir}/${names.settingsFile}',
        render(updaterSettingsTemplate, values));
    w.createOnly('${c.updaterDir}/${names.criteriaFile}',
        render(updaterCriteriaTemplate, values));
    w.createOnly(uiPath, uiTemplate);
    final modeChanged = uiMode != null && uiMode != c.ui;
    final example = '${c.updaterDir}/${updateUiExampleFile(c.ui)}';
    if (modeChanged) {
      // O arquivo é do projeto: o modelo novo vai ao lado, como exemplo.
      w.write(example, uiTemplate);
    }
    w.save();
    warnReplaced(w);

    if (names.usesLegacy) {
      out('Nomes antigos em uso (${names.settingsFile}, ${names.criteriaFile}, '
          '${names.criteriaSymbol}, ${names.stepsSymbol}): o app_update.dart '
          'foi gerado com eles. Desde a 0.5.0 o padrão é '
          '${UpdaterNames.english.settingsFile}, '
          '${UpdaterNames.english.criteriaFile}, '
          '${UpdaterNames.english.criteriaSymbol} e '
          '${UpdaterNames.english.stepsSymbol}; para trocar, renomeie os '
          'arquivos e os símbolos e rode "ship add updater" de novo.');
    }

    if (modeChanged) {
      warn('updater.ui mudou de $uiMode para ${c.ui}, mas $uiPath é seu e '
          'não foi tocado. O modelo novo está em $example: copie o que '
          'quiser para $updateUiFile, troque a 1ª linha para '
          '"${updateUiMarker(c.ui)}" e apague o exemplo. Para o '
          'app_update.dart do modo ${c.ui} compilar, $updateUiFile precisa '
          'ter: ${updaterUiSymbols[c.ui]!.join('; ')}.');
    }

    out('Ajustes no projeto:');
    applyPatch('pubspec.yaml', (s) {
      final dep = ensureDependency(s, 'dependencies', 'desktop_updater_flutter',
          kitDependency(c, 'desktop_updater_flutter'),
          replace: true);
      final asset = ensureAsset(dep.text, c.publicKeys);
      return Patch(asset.text, changed: dep.changed || asset.changed);
    });

    final importPath = c.updaterDir.substring(4);
    out(render(updaterNextSteps, {
      'import_core': 'package:${project.name}/$importPath/app_update.dart',
      'state_main': updaterStateMain[c.state]!,
      'criteria_path': '${c.updaterDir}/${names.criteriaFile}',
      'settings_path': '${c.updaterDir}/${names.settingsFile}',
      'ui_file': uiPath,
      'ui': c.ui,
      'kit_docs': values['kit_docs']!,
    }));
    return 0;
  }
}

/// Valores dos modelos do instalador (`setup.iss`, `setup.extra.iss`,
/// `build_installer.ps1`); também usados nos testes.
Map<String, String> installerValues(ShipConfig c) {
  final values = {
    'app_name': c.appName,
    'binary': c.binary,
    'mutex': c.mutex,
    'publisher': c.publisher,
    'data_folder': c.dataFolder,
    'installer_guid': c.installerGuid,
    'setup_prefix': c.setupName('X').replaceAll('-Setup-X.exe', ''),
    'language': c.language,
    'language_file': innoLanguageFile[c.language]!,
    'kit_docs': kitDocsUrl(c.kitGit, c.kitRef),
  };
  values['close_app_message'] =
      render(innoCloseAppMessage[c.language]!, values).replaceAll("'", "''");
  values['open_app_label'] = render(innoOpenAppLabel[c.language]!, values);
  return values;
}

/// Valores dos modelos do updater (também usados nos testes). [names]: os
/// nomes do projeto (padrão: os em inglês, de projeto novo).
Map<String, String> appUpdateValues(ShipConfig c,
        [UpdaterNames names = UpdaterNames.english,
        // update_ui.dart custom de até a 0.5.x (buildUpdateFooter)
        bool legacyFooter = false]) =>
    {
      'app_name': c.appName.replaceAll("'", r"\'"),
      'app_id': c.appId,
      'data_folder': c.dataFolder,
      'keys_asset': c.publicKeys,
      'ui': c.ui,
      'ui_overlay_args': legacyFooter
          ? updaterUiOverlayArgsLegacyFooter
          : updaterUiOverlayArgs[c.ui]!,
      'kit_docs': kitDocsUrl(c.kitGit, c.kitRef),
      ...names.values,
    };

/// `ship add criterion <id>` — esqueleto de critério no arquivo de
/// critérios (`criteria.dart`, ou o `criterios.dart` de até a 0.4.0).
class AddCriterionCommand extends ShipCommand {
  AddCriterionCommand() {
    argParser
      ..addOption('label', help: 'Texto do critério no modal.')
      ..addFlag('dry-run',
          negatable: false, help: 'Mostra o que faria, sem gravar nada.');
  }
  @override
  final name = 'criterion';
  @override
  final description = 'Acrescenta um critério de aceite (esqueleto) em '
      '<updater.dir>/criteria.dart.';
  @override
  String get invocation => 'ship add criterion <id> [--label "Texto"]';

  static final _id = RegExp(r'^[a-z][a-z0-9_]*$');

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) usageException('Informe o id do critério.');
    final id = rest.single;
    if (!_id.hasMatch(id)) {
      usageException('id inválido: "$id" (minúsculas, números e _, começando '
          'por letra; ex.: fila_vazia)');
    }
    final label = ((argResults!['label'] as String?) ?? 'TODO: $id')
        .replaceAll(r'\', r'\\')
        .replaceAll("'", r"\'")
        .replaceAll(r'$', r'\$');
    final names = UpdaterNames.detect(path(config.updaterDir));
    final relative = '${config.updaterDir}/${names.criteriaFile}';
    final file = File(path(relative));
    if (!file.existsSync()) {
      fail('$relative não existe: rode "ship add updater" antes.');
    }
    final text = file.readAsStringSync();
    // só linhas de código (o exemplo comentado não conta)
    final existing =
        RegExp('^\\s*id:\\s*[\'"]${RegExp.escape(id)}[\'"]', multiLine: true);
    if (existing.hasMatch(text)) {
      fail('o critério "$id" já existe em $relative');
    }
    final eol = text.contains('\r\n') ? '\r\n' : '\n';
    final snippet = render(criterionSkeleton, {'id': id, 'label': label})
        .replaceAll('\r\n', '\n')
        .replaceAll('\n', eol);
    // Acima da marca (a de agora ou a de até a 0.4.0); sem marca, antes do
    // "];" que fecha a lista de critérios.
    var marker = text.indexOf(criteriaMarker);
    if (marker < 0) marker = text.indexOf(legacyCriteriaMarker);
    final int lineStart;
    final String insert;
    if (marker >= 0) {
      lineStart = text.lastIndexOf('\n', marker) + 1;
      insert = snippet + eol;
    } else if (criteriaListEnd(text) case final end?
        when _endsListItem(text.substring(0, end))) {
      lineStart = end;
      insert = snippet;
    } else {
      warn('não achei onde inserir em $relative (nem a marca '
          '"$criteriaMarker", nem a lista ${names.criteriaSymbol} terminando '
          'em "];"). Cole na lista de critérios:');
      out(snippet);
      return 0;
    }
    if (argResults!['dry-run'] as bool) {
      out('  ~ alteraria   $relative (critério "$id")');
      return 0;
    }
    file.writeAsStringSync(
        text.substring(0, lineStart) + insert + text.substring(lineStart));
    out('  ~ alterado    $relative (critério "$id")');
    out('Preencha o check (e o fix, se houver). Guia: '
        '${kitDocsUrl(config.kitGit, config.kitRef)}/12-criterios-de-aceite.md');
    return 0;
  }

  /// A última linha de código de [before] termina em `[` ou `,`: dá para
  /// acrescentar um item na lista sem mexer no que já existe.
  static bool _endsListItem(String before) {
    for (final line in before.split('\n').reversed) {
      final code = line.trim();
      if (code.isEmpty || code.startsWith('//')) continue;
      return code.endsWith('[') || code.endsWith(',');
    }
    return false;
  }
}

/// `ship prepare X.Y.Z` — versão no pubspec + notas da versão.
class PrepareCommand extends ShipCommand with _Writes {
  PrepareCommand() {
    addWriteFlags();
    argParser.addOption('build',
        help: 'Build number (padrão: o atual + 1). Precisa sempre subir.');
  }
  @override
  final name = 'prepare';
  @override
  final description = 'Prepara uma release: versão X.Y.Z+N no pubspec e '
      'release-notes/X.Y.Z.json a partir do modelo. Não cria tag.';
  @override
  String get invocation => 'ship prepare X.Y.Z [--build N]';

  @override
  Future<int> run() async {
    final c = config;
    final version = versionArg();
    final ProjectInfo project;
    try {
      project = ProjectInfo.detect(root);
    } on ProjectException catch (e) {
      fail(e.message);
    }
    final currentBuild = project.build ?? 0;
    final buildArg = argResults!['build'] as String?;
    final build = buildArg == null ? currentBuild + 1 : int.tryParse(buildArg);
    if (build == null || build < 0) fail('--build inválido: $buildArg');
    if (build <= currentBuild) {
      fail('o build ($build) precisa ser maior que o atual ($currentBuild): '
          'é por ele que o app sabe que há versão nova');
    }
    final current =
        project.version == null ? null : Version.parse(project.version!);
    if (current != null && version < current) {
      fail('a versão $version é menor que a atual ($current)');
    }

    out('Versão: ${project.version ?? '-'}+$currentBuild → $version+$build');
    applyPatch('pubspec.yaml', (s) => setVersion(s, version.toString(), build));

    // As notas já vêm com "platforms" preenchido com as plataformas ligadas;
    // com as duas, numa versão só para uma, apague a outra.
    final platforms = enabledPlatforms(android: c.androidEnabled);
    final model = File(path('${c.notesDir}/_modelo.json'));
    writer().createOnly(
        '${c.notesDir}/$version.json',
        notesFromModel(
            model.existsSync() ? model.readAsStringSync() : releaseNotesModel,
            platforms));
    final platformsHint = platforms.length > 1
        ? '     platforms: sai para ${platforms.join(' e ')}; numa versão só '
            'para uma, apague a outra\n'
        : '     platforms: sai para ${platforms.single}\n';

    out('''

Agora:
  1. Escreva as notas em ${c.notesDir}/$version.json (urgency, auto_open, notes)
$platformsHint  2. dart run ship:ship check-notes $version
  3. git add -A && git commit -m "release $version" && git push
  4. git tag v$version && git push origin v$version   (dispara o pipeline)
O ship não cria a tag: ela publica para todos os usuários.''');
    return 0;
  }
}
