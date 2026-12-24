import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../config.dart';
import '../kit_pin.dart';
import '../mobile_build.dart';
import '../release.dart';
import 'base.dart';

/// `ship check-notes X.Y.Z`
class CheckNotesCommand extends ShipCommand {
  @override
  final name = 'check-notes';
  @override
  final description = 'Valida release-notes/X.Y.Z.json.';
  @override
  String get invocation => 'ship check-notes X.Y.Z';

  @override
  Future<int> run() async {
    final version = versionArg();
    final file = path('${config.notesDir}/$version.json');
    final notes = readNotes(file);
    final errors = validateNotes(notes, version);
    if (errors.isNotEmpty) {
      fail('notas da versão $version inválidas:\n'
          '${errors.map((e) => '  - $e').join('\n')}');
    }
    final left = platformsLeftOutWarning(
        notes, enabledPlatforms(android: config.androidEnabled));
    if (left != null) warn(left);
    out('Notas da versão $version OK (urgency: ${notes['urgency']}, '
        'auto_open: ${notes['auto_open'] ?? false}, sai para: '
        '${notesPlatforms(notes).where(enabledPlatforms(android: config.androidEnabled).contains).join(', ')})');
    return 0;
  }
}

/// `ship manifest` — gera o manifesto de UMA plataforma (sem assinatura):
/// `--installer-x64` → dist/version.json (Windows); `--installer-android` →
/// dist/version-android.json.
class ManifestCommand extends ShipCommand {
  ManifestCommand() {
    argParser
      ..addOption('version', help: 'X.Y.Z')
      ..addOption('build', help: 'Build number (o +N do pubspec)')
      ..addOption('installer-x64', help: 'Caminho do instalador x64')
      ..addOption('installer-android',
          help: 'Caminho do .apk assinado (com android.enabled no ship.yaml)')
      ..addOption('dist-repo', help: 'DONO/NOME do repositório de distribuição')
      ..addOption('base-url',
          help: 'SÓ ENSAIO: http://127.0.0.1:<porta> (o mesmo -RehearsalUrl '
              'do build). Troca o GitHub e dispensa o --dist-repo.')
      ..addOption('out',
          help: 'Padrão: dist/version.json (Windows) ou '
              'dist/version-android.json (Android).');
  }
  @override
  final name = 'manifest';
  @override
  final description = 'Gera o manifesto de uma plataforma (version.json do '
      'Windows ou version-android.json), ainda sem assinatura, a partir das '
      'notas e do instalador.';

  @override
  Future<int> run() async {
    final c = config;
    final version = versionArg();
    final build = int.tryParse(option('build'));
    if (build == null || build < 0) fail('--build inválido');
    final baseUrl = (argResults!['base-url'] as String? ?? '').trim();
    final String releases;
    if (baseUrl.isNotEmpty) {
      if (!isLoopbackHttpUrl(baseUrl)) {
        fail('--base-url só aceita endereço local (http://127.0.0.1:<porta> '
            'ou http://localhost:<porta>): "$baseUrl"');
      }
      // O mesmo caminho que o app usa no ensaio: <base>/download/...
      releases = baseUrl.replaceFirst(RegExp(r'/+$'), '');
      warn('manifesto de ENSAIO ($releases): nunca publique este arquivo');
    } else {
      final distRepo = option('dist-repo');
      if (!RegExp(r'^[\w.-]+/[\w.-]+$').hasMatch(distRepo)) {
        fail('--dist-repo inválido: "$distRepo" (use DONO/NOME; no GitHub é '
            'a VARIÁVEL UPDATE_DIST_REPO, não secret)');
      }
      releases = 'https://github.com/$distRepo/releases';
    }

    final installers = <String, Map<String, dynamic>>{};
    for (final (key, option) in [
      ('x64', 'installer-x64'),
      (androidInstallerKey, 'installer-android'),
    ]) {
      final given = (argResults![option] as String? ?? '').trim();
      if (given.isEmpty) continue;
      final file = File(p.absolute(root, given));
      if (!file.existsSync()) fail('instalador não existe: ${file.path}');
      final digest = await crypto.sha256.bind(file.openRead()).first;
      installers[key] = {
        'url': '$releases/download/v$version/${p.basename(file.path)}',
        'size': file.lengthSync(),
        'sha256': digest.toString(),
      };
    }
    if (installers.isEmpty) {
      fail('informe --installer-x64 (Windows) ou --installer-android');
    }
    if (installers.length > 1) {
      fail('um manifesto por plataforma: gere um com --installer-x64 '
          '(${manifestNames[windowsPlatform]}) e outro com '
          '--installer-android (${manifestNames[androidPlatform]})');
    }
    final platform = installers.containsKey(androidInstallerKey)
        ? androidPlatform
        : windowsPlatform;
    if (platform == androidPlatform && !c.androidEnabled) {
      warn('--installer-android sem android.enabled no ship.yaml');
    }
    final notes = readNotes(path('${c.notesDir}/$version.json'));
    if (!notesPlatforms(notes).contains(platform)) {
      fail('${c.notesDir}/$version.json tem "platforms": '
          '${jsonEncode(notes['platforms'])}, sem "$platform"');
    }

    try {
      final manifest = buildManifest(
        appId: c.appId,
        channel: c.channel,
        version: version,
        build: build,
        notes: notes,
        installers: installers,
        allowLoopbackHttp: baseUrl.isNotEmpty,
        history: collectHistory(this, c, version, platform: platform).entries,
        onWarning: warn,
      );
      final outFile = File(p.absolute(root,
          argResults!['out'] as String? ?? 'dist/${manifestNames[platform]}'));
      outFile.parent.createSync(recursive: true);
      outFile.writeAsBytesSync(encodeManifest(manifest));
      out('Manifesto gerado: ${outFile.path}');
    } on ReleaseException catch (e) {
      fail(e.message);
    }
    return 0;
  }
}

/// `ship sign` — assina com UPDATE_SIGNING_KEY.
class SignCommand extends ShipCommand {
  SignCommand() {
    argParser
      ..addOption('manifest', defaultsTo: 'dist/version.json')
      ..addOption('key-file',
          help: 'SÓ ENSAIO: lê a chave privada deste arquivo (o .txt do '
              '"ship keygen" ou só a chave) em vez de UPDATE_SIGNING_KEY.');
  }
  @override
  final name = 'sign';
  @override
  final description =
      'Assina o manifesto com a chave privada da variável UPDATE_SIGNING_KEY '
      '(ou de --key-file, no ensaio) e grava <manifesto>.sig. Recusa se a '
      'chave não for par de nenhuma chave pública do projeto.';

  @override
  Future<int> run() async {
    final keyFile = argResults!['key-file'] as String?;
    final String key;
    if (keyFile == null || keyFile.isEmpty) {
      key = signingKey();
    } else {
      final file = File(p.absolute(root, keyFile));
      if (!file.existsSync()) fail('--key-file não existe: ${file.path}');
      key = privateKeyFromFile(file.readAsStringSync()) ??
          fail('não achei a chave privada em ${file.path} (use o .txt do '
              '"ship keygen" ou um arquivo só com a chave)');
    }
    final source = keyFile == null || keyFile.isEmpty
        ? 'UPDATE_SIGNING_KEY'
        : 'a chave de $keyFile';
    final keys = readPublicKeys(path(config.publicKeys));
    final String public;
    try {
      public = await publicKeyOf(key);
    } on ReleaseException catch (e) {
      fail('$source inválida: ${e.message}');
    } on FormatException {
      fail('$source não é base64 válido');
    }
    if (!keys.contains(public)) {
      fail('$source (pública $public) NÃO é par de '
          'nenhuma chave em ${config.publicKeys}. Os apps instalados '
          'rejeitariam a atualização. Corrija o secret ou o arquivo de '
          'chaves (docs/09-problemas.md, "chave não confere").');
    }
    final manifest = File(p.absolute(root, argResults!['manifest'] as String));
    if (!manifest.existsSync()) fail('manifesto não existe: ${manifest.path}');
    final signature = await sign(manifest.readAsBytesSync(), key);
    File('${manifest.path}.sig').writeAsStringSync(signature);
    out('Assinado: ${manifest.path}.sig (chave pública $public)');
    return 0;
  }
}

/// `ship verify` — confere a assinatura contra as chaves públicas.
class VerifyCommand extends ShipCommand {
  VerifyCommand() {
    argParser
      ..addOption('manifest', defaultsTo: 'dist/version.json')
      ..addOption('keys', help: 'Padrão: release.public_keys do ship.yaml');
  }
  @override
  final name = 'verify';
  @override
  final description =
      'Confere <manifesto>.sig contra as chaves públicas (o mesmo que o app faz).';

  @override
  Future<int> run() async {
    final manifest = File(p.absolute(root, argResults!['manifest'] as String));
    final sigFile = File('${manifest.path}.sig');
    if (!manifest.existsSync()) fail('manifesto não existe: ${manifest.path}');
    if (!sigFile.existsSync()) fail('assinatura não existe: ${sigFile.path}');
    final keysPath = argResults!['keys'] as String? ?? config.publicKeys;
    final keys = readPublicKeys(p.absolute(root, keysPath));
    if (keys.isEmpty) {
      fail('$keysPath sem chaves públicas (rode: dart run ship:ship keygen)');
    }
    final ok = await verify(
        manifest.readAsBytesSync(), sigFile.readAsStringSync(), keys);
    if (!ok) fail('ASSINATURA INVÁLIDA para as chaves de $keysPath');
    out('Assinatura OK');
    return 0;
  }
}

/// `ship public-key` — só a pública da privada em UPDATE_SIGNING_KEY.
class PublicKeyCommand extends ShipCommand {
  @override
  final name = 'public-key';
  @override
  final description = 'Mostra SÓ a chave pública da privada em '
      'UPDATE_SIGNING_KEY (para conferir o par sem expor a privada).';

  @override
  Future<int> run() async {
    try {
      out(await publicKeyOf(signingKey()));
    } on ReleaseException catch (e) {
      fail('UPDATE_SIGNING_KEY inválida: ${e.message}');
    } on FormatException {
      fail('UPDATE_SIGNING_KEY não é base64 válido');
    }
    return 0;
  }
}

/// `ship ci-check` — primeiro passo do pipeline: confere tudo e exporta os
/// valores do ship.yaml para os próximos passos.
class CiCheckCommand extends ShipCommand {
  CiCheckCommand() {
    argParser
      ..addOption('tag', help: 'vX.Y.Z (github.ref_name)')
      ..addOption('dist-repo', help: 'vars.UPDATE_DIST_REPO')
      ..addOption('default-branch',
          help: 'Se informado, a tag precisa estar nesta branch')
      ..addOption('github-output', help: r'Arquivo $GITHUB_OUTPUT');
  }
  @override
  final name = 'ci-check';
  @override
  final description = 'Usado pelo pipeline: confere tag, pubspec, branch, '
      'repositório de distribuição, chaves e notas.';

  @override
  Future<int> run() async {
    final c = config;
    final errors = <String>[];

    final tag = option('tag');
    final m = RegExp(r'^v(\d+\.\d+\.\d+)$').firstMatch(tag);
    if (m == null) fail('tag inválida: $tag (use vX.Y.Z)');
    final version = m[1]!;

    final pubspec = loadYaml(File(path('pubspec.yaml')).readAsStringSync());
    final pv = RegExp(r'^(\d+\.\d+\.\d+)\+(\d+)$')
        .firstMatch('${(pubspec as YamlMap)['version']}');
    String build = '';
    if (pv == null) {
      errors.add('pubspec.yaml precisa de "version: X.Y.Z+N"');
    } else {
      build = pv[2]!;
      if (pv[1] != version) {
        errors.add('tag v$version diferente do pubspec (${pv[1]}): rode '
            '"ship prepare $version", faça commit e recrie a tag');
      }
    }

    final distRepo = argResults!['dist-repo'] as String? ?? '';
    if (!RegExp(r'^[\w.-]+/[\w.-]+$').hasMatch(distRepo)) {
      errors.add('dist-repo inválido: "$distRepo". Crie a VARIÁVEL (não '
          'secret) UPDATE_DIST_REPO = DONO/NOME em Settings > Secrets and '
          'variables > Actions > Variables');
    }

    final branch = argResults!['default-branch'] as String?;
    if (branch != null && branch.isNotEmpty) {
      final r = Process.runSync(
          'git', ['merge-base', '--is-ancestor', 'HEAD', 'origin/$branch'],
          workingDirectory: root);
      if (r.exitCode != 0) {
        errors.add('a tag precisa apontar para um commit da branch $branch '
            '(faça push antes de criar a tag)');
      }
    }

    final keys = readPublicKeys(path(c.publicKeys));
    if (keys.isEmpty) {
      errors.add('${c.publicKeys} sem chaves públicas (rode ship keygen)');
    }

    // O workflow precisa rodar o mesmo kit do pubspec.lock (docs/14, 4).
    final pin = checkWorkflowPin(root);
    if (pin.level != PinLevel.ok) {
      errors.add('${pin.message}${pin.fix == null ? '' : ' → ${pin.fix}'}');
    }

    if (c.androidEnabled) errors.addAll(_androidErrors());

    final notesFile = '${c.notesDir}/$version.json';
    var platforms = releasePlatforms;
    if (!File(path(notesFile)).existsSync()) {
      errors.add('faltou $notesFile');
    } else {
      final notes = readNotes(path(notesFile));
      final notesErrors = validateNotes(notes, Version.parse(version));
      errors.addAll(notesErrors.map((e) => '$notesFile: $e'));
      if (notesErrors.isEmpty) {
        platforms = notesPlatforms(notes);
        final left = platformsLeftOutWarning(
            notes, enabledPlatforms(android: c.androidEnabled));
        if (left != null) {
          warn('$notesFile: $left');
          // Anotação no resumo do pipeline do GitHub.
          if (Platform.environment['GITHUB_ACTIONS'] == 'true') {
            out('::warning file=$notesFile::$left');
          }
        }
      }
    }
    // Sem o campo, a versão sai para todas as plataformas do projeto.
    final windows = platforms.contains(windowsPlatform);
    final android = c.androidEnabled && platforms.contains(androidPlatform);
    if (platforms.contains(androidPlatform) &&
        !c.androidEnabled &&
        platforms.length == 1) {
      errors.add('$notesFile: "platforms" só com "android", mas '
          'android.enabled está desligado no ship.yaml');
    }
    // Notas antigas inválidas só ficam fora do histórico (avisa, não recusa).
    collectHistory(this, c, Version.parse(version));

    if (errors.isNotEmpty) {
      fail('release recusada:\n${errors.map((e) => '  - $e').join('\n')}');
    }

    final outputs = {
      'version': version,
      'build': build,
      'setup': c.setupName(version),
      // Plataformas desta versão (a de fora mantém o manifesto anterior).
      'windows': '$windows',
      'android': '$android',
      'android_enabled': '${c.androidEnabled}',
      'apk': android ? c.apkName(version) : '',
      'notes': notesFile,
      'channel': c.channel,
      'app_name': c.appName,
      'rtdb_path': c.firebaseRtdbPath,
      'dart_packages': c.dartPackages.join(' '),
    };
    final ghOutput = argResults!['github-output'] as String?;
    if (ghOutput != null && ghOutput.isNotEmpty) {
      File(ghOutput).writeAsStringSync(
          outputs.entries.map((e) => '${e.key}=${e.value}\n').join(),
          mode: FileMode.append);
    }
    out('Release $version+$build OK');
    outputs.forEach((k, v) => out('  $k: $v'));
    return 0;
  }
}

extension on CiCheckCommand {
  /// Com Android: o Gradle precisa existir e usar o build do pubspec como
  /// versionCode (o Android recusa instalar por cima com um versionCode
  /// igual ou menor).
  List<String> _androidErrors() {
    final gradle = [
      'android/app/build.gradle.kts',
      'android/app/build.gradle',
    ].map((f) => File(path(f))).where((f) => f.existsSync()).toList();
    if (gradle.isEmpty) {
      return [
        'android.enabled sem android/app/build.gradle(.kts): crie com '
            '"flutter create --platforms=android ."'
      ];
    }
    final errors = <String>[];
    for (final f in gradle) {
      final fixed = hardcodedVersionCode(f.readAsStringSync());
      if (fixed != null) {
        errors.add('${p.relative(f.path, from: root)}: versionCode fixo '
            '($fixed). Use flutter.versionCode (o build do pubspec)');
      }
    }
    return errors;
  }
}

/// Lê o release-notes/ e as tags do git e monta o `history` de [version].
/// Os avisos saem pelo [ShipCommand.warn] de [cmd]; nada aqui falha a
/// release.
NotesHistory collectHistory(ShipCommand cmd, ShipConfig c, Version version,
    {String? platform}) {
  if (c.notesHistory <= 0) return const NotesHistory([], []);
  final dir = Directory(cmd.path(c.notesDir));
  final notes = <Version, Object?>{};
  if (dir.existsSync()) {
    for (final f in dir.listSync().whereType<File>()) {
      final name = p.basename(f.path);
      final m = RegExp(r'^(\d+\.\d+\.\d+)\.json$').firstMatch(name);
      if (m == null) continue; // _modelo.json, README.md...
      Object? content;
      try {
        content = jsonDecode(f.readAsStringSync());
      } on FormatException {
        content = null;
      }
      notes[Version.parse(m[1]!)] = content;
    }
  }

  final hasPrevious = notes.keys.any((v) => v < version);
  final published = hasPrevious ? releasedVersions(cmd.root) : null;
  final history = buildHistory(
    version: version,
    notes: notes,
    published: published,
    limit: c.notesHistory,
    notesDir: c.notesDir,
    platform: platform,
  );
  if (hasPrevious && published == null) {
    cmd.warn('sem tags vX.Y.Z no git: o histórico usa todas as notas '
        'anteriores de ${c.notesDir}/ (no pipeline o checkout traz as tags)');
  }
  history.warnings.forEach(cmd.warn);
  return history;
}

/// Versões com tag `vX.Y.Z` no git (as que foram lançadas), ou `null` se
/// não houver git ou nenhuma tag.
Set<Version>? releasedVersions(String root) {
  try {
    final r =
        Process.runSync('git', ['tag', '--list', 'v*'], workingDirectory: root);
    if (r.exitCode != 0) return null;
    final out = <Version>{};
    for (final line in '${r.stdout}'.split('\n')) {
      final m = RegExp(r'^v(\d+\.\d+\.\d+)$').firstMatch(line.trim());
      if (m != null) out.add(Version.parse(m[1]!));
    }
    return out.isEmpty ? null : out;
  } on ProcessException {
    return null;
  }
}
