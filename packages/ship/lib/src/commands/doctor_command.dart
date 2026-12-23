import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../config.dart';
import '../kit_pin.dart';
import '../mobile_build.dart';
import '../project.dart';
import '../release.dart';
import '../templates/project.dart'
    show androidDebugManifestPath, androidDebugNetworkConfigPath;
import '../templates/update_ui.dart';
import '../templates/windows.dart' show issExtraFile;
import '../templates/updater.dart';
import '../updater_names.dart';
import '../version.dart';
import '../writer.dart';
import 'base.dart';

enum _Level { ok, warn, error }

class _Check {
  final _Level level;
  final String text;
  final String? fix;
  const _Check(this.level, this.text, [this.fix]);
}

/// `ship doctor` — confere se o projeto está pronto para a release.
class DoctorCommand extends ShipCommand {
  @override
  final name = 'doctor';
  @override
  final description = 'Confere configuração, arquivos gerados, chaves e git. '
      'Sai com erro se algo impede a release.';

  @override
  Future<int> run() async {
    final checks = <_Check>[];
    void ok(String t) => checks.add(_Check(_Level.ok, t));
    void warning(String t, [String? fix]) =>
        checks.add(_Check(_Level.warn, t, fix));
    void error(String t, [String? fix]) =>
        checks.add(_Check(_Level.error, t, fix));

    final ShipConfig c;
    try {
      c = ShipConfig.load(root);
      ok('$configFileName válido');
    } on ShipConfigException catch (e) {
      error(e.toString());
      return _report(checks);
    }
    final ProjectInfo project;
    try {
      project = ProjectInfo.detect(root);
    } on ProjectException catch (e) {
      error(e.message);
      return _report(checks);
    }

    // Versão ----------------------------------------------------------------
    if (project.version == null || project.build == null) {
      error('pubspec.yaml sem "version: X.Y.Z+N"', 'ship prepare 1.0.0');
    } else {
      ok('versão ${project.version}+${project.build}');
    }

    // Windows ---------------------------------------------------------------
    if (!project.hasWindows) {
      error('sem a pasta windows/', 'flutter create --platforms=windows .');
    } else if (project.binaryName != c.binary) {
      error(
          'app.binary "${c.binary}" ≠ BINARY_NAME "${project.binaryName}" '
              'do windows/CMakeLists.txt',
          'deixe os dois iguais');
    } else {
      ok('executável ${c.binary}.exe');
    }

    final mainCpp = _read('windows/runner/main.cpp');
    if (mainCpp == null ||
        !mainCpp.contains('kSingleInstanceMutex[] = L"${c.mutex}"')) {
      error(
          'main.cpp sem o mutex "${c.mutex}" (o instalador não detecta o '
              'app aberto)',
          'ship add release');
    } else {
      ok('instância única (${c.mutex})');
    }

    if (project.usesWebviewWindows) {
      final cmake = _read('windows/CMakeLists.txt') ?? '';
      if (!cmake
          .contains('_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS')) {
        error(
            'webview_windows sem a definição de coroutine (build falha no '
                'Visual Studio 2026: STL1011)',
            'ship add release');
      } else {
        ok('webview_windows com a definição de coroutine');
      }
    }

    // Instalador ------------------------------------------------------------
    final iss = _read('installer/setup.iss');
    if (iss == null) {
      error('installer/setup.iss não existe', 'ship add release');
    } else {
      if (!iss.contains('AppId={{${c.installerGuid}}')) {
        error('setup.iss com AppId diferente do ship.yaml', 'ship add release');
      }
      if (!iss.contains('#define AppMutexName "${c.mutex}"')) {
        error('setup.iss com mutex diferente do ship.yaml', 'ship add release');
      }
      if (iss.contains('AppId={{${c.installerGuid}}') &&
          iss.contains('#define AppMutexName "${c.mutex}"')) {
        ok('instalador em dia com o ship.yaml');
      }
      final extra = File(path('installer/$issExtraFile'));
      if (!iss.contains('#include "$issExtraFile"')) {
        warning(
            'setup.iss sem o #include do $issExtraFile (gerado por versão '
                'antiga do kit)',
            'ship add release');
      } else if (!extra.existsSync()) {
        error(
            'installer/$issExtraFile não existe: o setup.iss o inclui e o '
                'Inno Setup falha sem ele',
            'ship add release (cria o modelo vazio)');
      } else if (_countBoms(extra.readAsBytesSync()) != 1) {
        warning(
            '$issExtraFile sem BOM (ou com mais de um): o Inno Setup lê os '
                'acentos errado',
            'salve em "UTF-8 com BOM" no editor');
      } else {
        ok('extras do instalador em $issExtraFile');
      }
    }
    final ps1 = File(path('installer/build_installer.ps1'));
    if (!ps1.existsSync()) {
      error('installer/build_installer.ps1 não existe', 'ship add release');
    } else {
      final b = ps1.readAsBytesSync();
      final boms = _countBoms(b);
      if (boms != 1) {
        error(
            'build_installer.ps1 com $boms BOM(s): o PowerShell 5.1 precisa '
                'de exatamente 1 (UTF-8 com BOM)',
            'ship add release');
      } else {
        ok('script de build (UTF-8 com BOM)');
      }
    }

    // Pipeline --------------------------------------------------------------
    if (kitRefsNeverPublished.contains(c.kitRef)) {
      error(
          'kit.ref "${c.kitRef}": essa tag nunca foi publicada no kit, e o '
              'flutter pub get falha',
          'kit.ref: v$kitVersion no $configFileName, flutter pub get, '
              'ship add release (de novo) e ship add updater');
    } else if (c.kitRefIsRelease) {
      ok('kit na versão ${c.kitRef}');
    } else {
      warning(
          'kit.ref "${c.kitRef}" não é uma versão do kit (vX.Y.Z): o projeto '
              'está fora de uma versão do kit; volte para uma tag antes da '
              'release',
          'kit.ref: v$kitVersion no $configFileName, depois ship add release '
              'e ship add updater');
    }
    final locked = lockedPackage(root, 'ship');
    final lockedRef = locked?.ref;
    if (locked?.source == 'git' &&
        lockedRef != null &&
        !isCommitSha(lockedRef) &&
        lockedRef != c.kitRef) {
      warning(
          'o pubspec.lock tem o kit em $lockedRef e o $configFileName em '
              '${c.kitRef}',
          'flutter pub get e depois dart run ship:ship add release');
    }
    final pin = checkWorkflowPin(root);
    switch (pin.level) {
      case PinLevel.ok:
        ok(pin.message);
      case PinLevel.warning:
        warning(pin.message, pin.fix);
      case PinLevel.error:
        error(pin.message, pin.fix);
    }

    // Gerados ---------------------------------------------------------------
    // O ship substitui os gerados a cada "add": edição à mão se perde.
    final registered = GeneratedFiles.registeredHashes(root);
    final edited = [
      for (final MapEntry(key: rel, value: hash) in registered.entries)
        if (File(path(rel)) case final f when f.existsSync())
          if (!GeneratedFiles.matches(f.readAsBytesSync(), hash)) rel
    ];
    for (final rel in edited) {
      final command = rel.startsWith('${c.updaterDir}/')
          ? 'ship add updater'
          : 'ship add release';
      warning(
          'arquivo gerado editado à mão: $rel será substituído no próximo '
              '"$command"',
          'leve o que é seu para settings.dart, criteria.dart, '
              'update_ui.dart, setup.extra.iss ou o '
              '$configFileName; veja a diferença com "git diff"');
    }
    if (registered.isNotEmpty && edited.isEmpty) {
      ok('arquivos gerados sem edição à mão');
    }

    // Chaves ----------------------------------------------------------------
    var keys = <String>[];
    try {
      keys = (jsonDecode(_read(c.publicKeys) ?? '{}')['keys'] as List?)
              ?.cast<String>() ??
          [];
    } catch (_) {
      error('${c.publicKeys} ilegível');
    }
    final valid = keys.where((k) {
      try {
        return base64.decode(k).length == 32;
      } on FormatException {
        return false;
      }
    }).toList();
    if (valid.isEmpty) {
      error(
          'nenhuma chave pública em ${c.publicKeys} (o app desliga a '
              'atualização)',
          'ship keygen');
    } else if (valid.length != keys.length) {
      error('${c.publicKeys} tem chave inválida');
    } else {
      ok('${valid.length} chave(s) pública(s)');
    }
    final secret = Platform.environment['UPDATE_SIGNING_KEY'];
    if (secret != null && secret.trim().isNotEmpty) {
      try {
        final pub = await publicKeyOf(secret);
        if (valid.contains(pub)) {
          ok('UPDATE_SIGNING_KEY (local) é par de uma chave do projeto');
        } else {
          error('UPDATE_SIGNING_KEY (local) NÃO é par de nenhuma chave do '
              'projeto (pública $pub)');
        }
      } catch (_) {
        error('UPDATE_SIGNING_KEY (local) inválida');
      }
    }

    // pubspec ---------------------------------------------------------------
    final pubspec = loadYaml(_read('pubspec.yaml')!) as YamlMap;
    final assets = (pubspec['flutter'] as YamlMap?)?['assets'] as YamlList?;
    final dir = c.publicKeys.substring(0, c.publicKeys.lastIndexOf('/') + 1);
    if (assets == null ||
        !(assets.contains(c.publicKeys) || assets.contains(dir))) {
      error(
          '${c.publicKeys} não está em flutter.assets (o app não acha as '
              'chaves)',
          'ship add release');
    } else {
      ok('chaves declaradas como asset');
    }
    if (!project.devDependencies.contains('ship')) {
      error(
          'ship não está em dev_dependencies (o pipeline usa "dart run ship:ship")',
          'ship add release');
    }
    if (!project.dependencies.contains('desktop_updater_flutter')) {
      warning('desktop_updater_flutter não está nas dependências',
          'ship add updater');
    }
    final pkg = statePackage[c.state];
    if (pkg != null && !project.dependencies.contains(pkg)) {
      warning('updater.state é ${c.state}, mas falta o pacote $pkg');
    }
    _checkKitSources(pubspec, ok, warning);

    // Aparência (update_ui.dart) -----------------------------------------
    // Só depois do "add updater" (o app_update.dart existe).
    final core = _read('${c.updaterDir}/app_update.dart');
    if (core != null) {
      // Ajustes e critérios (settings.dart e criteria.dart; até a 0.4.0,
      // ajustes.dart e criterios.dart) -------------------------------------
      final names = UpdaterNames.detect(path(c.updaterDir));
      final settingsPath = '${c.updaterDir}/${names.settingsFile}';
      // Desde a 0.3.0 os textos são uma função, no arquivo de ajustes.
      final newCore = core.contains('appUpdateTexts(context)');
      if (!newCore) {
        warning(
            'app_update.dart de versão antiga do kit (textos dentro dele, '
                'sem o ${names.settingsFile})',
            'ship add updater --dry-run, leve o que mudou no app_update.dart '
                'para o ${names.settingsFile} que ele cria e rode ship add '
                'updater');
      } else if (_read(settingsPath) == null) {
        error('$settingsPath não existe (o app_update.dart importa ele)',
            'ship add updater (cria o modelo)');
      } else {
        ok('textos, aparelho e armazenamento em $settingsPath');
      }
      if (newCore) {
        final expected = [
          "import '${names.settingsFile}';",
          "import '${names.criteriaFile}';",
          'criteria: ${names.criteriaSymbol},',
          'steps: ${names.stepsSymbol},',
        ];
        final missing = expected.where((e) => !core.contains(e)).toList();
        if (missing.isNotEmpty) {
          warning(
              'app_update.dart não usa os nomes do projeto (falta '
                  '${missing.join(' ')})',
              'ship add updater (gera com os nomes que o projeto tem)');
        }
      }
      if (names.usesLegacy) {
        ok('nomes de até a 0.4.0 em uso (${names.settingsFile}, '
            '${names.criteriaFile}, ${names.criteriaSymbol}, '
            '${names.stepsSymbol}): funcionam; o padrão novo é '
            '${UpdaterNames.english.settingsFile}, '
            '${UpdaterNames.english.criteriaFile}, '
            '${UpdaterNames.english.criteriaSymbol} e '
            '${UpdaterNames.english.stepsSymbol}');
      }
      final oldUses = _oldTextsUses();
      if (oldUses.isNotEmpty) {
        final shown = oldUses.take(5).join(', ');
        final more = oldUses.length > 5 ? ' e mais ${oldUses.length - 5}' : '';
        final msg = 'appUpdateTexts.xxx em $shown$more: desde a 0.3.0 os '
            'textos são uma função';
        final fix = 'troque por appUpdateTexts(context).xxx (importe o '
            '${names.settingsFile})';
        // Com o app_update.dart novo isso não compila; com o antigo, ainda
        // compila, mas quebra no próximo "add updater".
        newCore ? error(msg, fix) : warning(msg, fix);
      }

      final uiPath = '${c.updaterDir}/$updateUiFile';
      final ui = _read(uiPath);
      if (ui == null) {
        warning('$uiPath não existe (o app_update.dart importa ele)',
            'ship add updater');
      } else {
        final mode = updateUiModeOf(ui);
        if (mode == null) {
          warning('$uiPath sem a 1ª linha "${updateUiMarker(c.ui)}"',
              'devolva a marca (o ship usa para saber o modo)');
        } else if (mode != c.ui) {
          warning(
              '$uiPath está no modo $mode, mas updater.ui é ${c.ui}',
              'ship add updater grava o exemplo do modo ${c.ui} ao lado; '
                  '${kitDocsUrl(c.kitGit, c.kitRef)}/'
                  '13-interface-personalizada.md');
        } else {
          ok('aparência da atualização: modo ${c.ui}');
        }
        // No custom a aparência é do projeto: o que ainda vem do kit pode
        // mudar sozinho ao atualizar o kit.
        if (mode == 'custom') {
          final code = [
            for (final line in ui.split('\n'))
              if (!line.trimLeft().startsWith('//')) line
          ].join('\n');
          final uses = [
            for (final MapEntry(:key, :value) in customKitLookUses.entries)
              if (code.contains(key)) value
          ];
          if (uses.isNotEmpty) {
            warning(
                'modo custom com aparência que ainda vem do kit '
                    '(${uses.join('; ')}): pode mudar ao atualizar o kit',
                'use ícones, cores e pulsar do próprio $updateUiFile, como '
                    'no modelo custom da 0.5.0 '
                    '(${kitDocsUrl(c.kitGit, c.kitRef)}/'
                    '13-interface-personalizada.md)');
          }
        }
      }
      final dir = Directory(path(c.updaterDir));
      final examples = dir.existsSync()
          ? dir
              .listSync()
              .whereType<File>()
              .map((f) => p.basename(f.path))
              .where(updateUiExamplePattern.hasMatch)
              .toList()
          : const <String>[];
      for (final e in examples..sort()) {
        warning('sobrou o exemplo ${c.updaterDir}/$e',
            'copie o que quiser para $updateUiFile e apague o exemplo');
      }
    }

    // Android ---------------------------------------------------------------
    if (c.androidEnabled) _checkAndroid(ok, warning, error);

    // Notas -----------------------------------------------------------------
    final model = _read('${c.notesDir}/_modelo.json');
    if (model == null) {
      warning('${c.notesDir}/_modelo.json não existe', 'ship add release');
    }
    if (project.version != null) {
      final notes = _read('${c.notesDir}/${project.version}.json');
      if (notes == null) {
        warning(
            'sem ${c.notesDir}/${project.version}.json (a tag '
                'v${project.version} vai falhar)',
            'ship prepare X.Y.Z');
      } else {
        ok('notas da versão ${project.version} existem '
            '(confira: ship check-notes ${project.version})');
      }
    }

    // Git -------------------------------------------------------------------
    if (project.gitOwner == null) {
      warning('sem remote "origin" do GitHub');
    }
    final tracked = _git(['ls-files', '--', 'chave-assinatura*', '*.private']);
    if (tracked != null && tracked.trim().isNotEmpty) {
      error(
          'arquivo de chave no git: ${tracked.trim().replaceAll('\n', ', ')}. '
          'Remova do histórico E troque a chave (ship keygen --replace)');
    }
    final local = Directory(root)
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('chave-assinatura'));
    for (final f in local) {
      warning('${p.basename(f.path)} está no projeto (fora do git). Guarde '
          'fora do computador e apague');
    }
    final ignore = _read('.gitignore') ?? '';
    if (!ignore.contains('/chave-assinatura*.txt') ||
        !ignore.contains('/dist/')) {
      warning('.gitignore sem /dist/ ou /chave-assinatura*.txt',
          'ship add release');
    }

    return _report(checks);
  }

  /// Com `android.enabled`: um só Gradle, a chave de release (com volta para
  /// debug sem o key.properties, para o build do pipeline), versionCode do
  /// pubspec, HTTP só no debug (ensaio) e nenhuma chave no git.
  void _checkAndroid(
      void Function(String) ok,
      void Function(String, [String?]) warning,
      void Function(String, [String?]) error) {
    const guide = 'docs/18-android.md';
    final kts = _read('android/app/build.gradle.kts');
    final groovy = _read('android/app/build.gradle');
    if (kts == null && groovy == null) {
      error('android.enabled sem android/app/build.gradle(.kts)',
          'flutter create --platforms=android .');
      return;
    }
    if (kts != null && groovy != null) {
      error(
          'dois Gradle em android/app (build.gradle e build.gradle.kts): '
              'uma mudança num deles pode não valer',
          'confira qual o Gradle usa e apague o outro ($guide)');
    }
    final gradle = kts ?? groovy!;
    final name = kts != null ? 'build.gradle.kts' : 'build.gradle';
    if (usesDebugSigning(gradle) && !hasReleaseKeyFallback(gradle)) {
      error(
          'android/app/$name assina o release com a chave de debug: os '
              'aparelhos não aceitam a atualização por cima',
          'chave de release pelo key.properties ($guide)');
    } else if (!usesDebugSigning(gradle)) {
      warning(
          'android/app/$name sem volta para a chave de debug: o build do '
              'pipeline roda sem key.properties e pode falhar',
          'release com key.properties, debug sem ele ($guide)');
    } else {
      ok('Android: chave de release pelo key.properties (debug sem ele)');
    }
    final code = hardcodedVersionCode(gradle);
    if (code != null) {
      error('android/app/$name com versionCode fixo ($code)',
          'use flutter.versionCode (o build do pubspec)');
    }
    final main = _read('android/app/src/main/AndroidManifest.xml') ?? '';
    if (allowsCleartext(main)) {
      error(
          'o AndroidManifest.xml principal libera HTTP (usesCleartextTraffic)',
          'libere só no debug: ship add release');
    }
    final debug = _read(androidDebugManifestPath) ?? '';
    if (_read(androidDebugNetworkConfigPath) == null ||
        !debug.contains('networkSecurityConfig')) {
      warning('ensaio no Android sem a configuração de rede do debug',
          'ship add release');
    } else {
      ok('Android: HTTP do ensaio só no debug');
    }
    final props = _read('android/key.properties');
    if (props != null) {
      final store = RegExp(r'^\s*storeFile\s*[=:]\s*(.+?)\s*$', multiLine: true)
          .firstMatch(props)?[1];
      if (store == null) {
        error('android/key.properties sem storeFile', guide);
      } else {
        final file =
            p.isAbsolute(store) ? store : p.join(root, 'android', 'app', store);
        if (!File(file).existsSync()) {
          error(
              'android/key.properties aponta para $store, que não existe: '
                  'o release sai com a chave de debug ou falha',
              'confira o caminho da chave ($guide)');
        } else {
          ok('Android: key.properties aponta para uma chave que existe');
        }
      }
    }
    final keys = _git(
        ['ls-files', '--', 'android/key.properties', '*.jks', '*.keystore']);
    if (keys != null && keys.trim().isNotEmpty) {
      error('chave do Android no git: ${keys.trim().replaceAll('\n', ', ')}. '
          'Remova do histórico e troque as senhas');
    }
  }

  /// Pacotes do kit fora do git preso à tag: cópia por `path:`,
  /// `dependency_overrides`, ou o motor (`desktop_updater`) direto.
  void _checkKitSources(YamlMap pubspec, void Function(String) ok,
      void Function(String, [String?]) warning) {
    var clean = true;
    for (final section in ['dependencies', 'dev_dependencies']) {
      final deps = pubspec[section];
      if (deps is! YamlMap) continue;
      for (final name in kitPackages) {
        final spec = deps[name];
        if (spec is YamlMap && spec['path'] != null) {
          clean = false;
          warning(
              '$name por path: (${spec['path']}) em $section: o projeto usa '
                  'uma cópia do kit, não a tag do kit.ref',
              'troque por git com o kit.ref (ship add release / ship add '
                  'updater regravam a linha), apague a cópia e rode flutter '
                  'pub get; o que era personalização vai para os arquivos '
                  'seus (docs/08)');
        }
      }
    }
    final overrides = pubspec['dependency_overrides'];
    if (overrides is YamlMap) {
      for (final name in kitPackages.where(overrides.containsKey)) {
        clean = false;
        warning(
            '$name em dependency_overrides: o build usa essa fonte, não a '
                'tag do kit.ref',
            'só para testar o kit; remova antes da release e rode flutter '
                'pub get');
      }
    }
    final deps = pubspec['dependencies'];
    if (deps is YamlMap && deps.containsKey('desktop_updater')) {
      clean = false;
      warning(
          'desktop_updater direto nas dependências: ele já vem pelo '
              'desktop_updater_flutter',
          'remova a linha do pubspec.yaml e rode flutter pub get');
    }
    if (clean) ok('pacotes do kit pelo git, no kit.ref');
  }

  /// Usos de `appUpdateTexts.xxx` (variável até a 0.2.0) no código do app.
  List<String> _oldTextsUses() {
    final lib = Directory(path('lib'));
    if (!lib.existsSync()) return const [];
    final use = RegExp(r'\bappUpdateTexts\.\w+');
    final found = <String>[];
    for (final f in lib.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final rel = p.relative(f.path, from: root).replaceAll(r'\', '/');
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (use.hasMatch(lines[i])) found.add('$rel:${i + 1}');
      }
    }
    return found..sort();
  }

  String? _read(String relative) {
    final f = File(path(relative));
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  String? _git(List<String> args) {
    try {
      final r = Process.runSync('git', args, workingDirectory: root);
      return r.exitCode == 0 ? '${r.stdout}' : null;
    } on ProcessException {
      return null;
    }
  }

  static int _countBoms(List<int> b) {
    var n = 0;
    while (b.length >= (n + 1) * 3 &&
        b[n * 3] == 0xEF &&
        b[n * 3 + 1] == 0xBB &&
        b[n * 3 + 2] == 0xBF) {
      n++;
    }
    return n;
  }

  int _report(List<_Check> checks) {
    for (final c in checks) {
      final mark = switch (c.level) {
        _Level.ok => '[ok]  ',
        _Level.warn => '[!]   ',
        _Level.error => '[ERRO]',
      };
      out('$mark ${c.text}');
      if (c.fix != null) out('       → ${c.fix}');
    }
    final errors = checks.where((c) => c.level == _Level.error).length;
    final warnings = checks.where((c) => c.level == _Level.warn).length;
    out('');
    out(errors == 0
        ? 'Pronto para release ($warnings aviso(s)).'
        : '$errors erro(s), $warnings aviso(s). Detalhes: docs/09-problemas.md');
    return errors == 0 ? 0 : 1;
  }
}
