import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;

import '../mobile_build.dart';
import '../patches.dart';
import '../project.dart';
import 'base.dart';

/// `ship build [apk|appbundle|ipa]` — build local de Android/iOS com a versão
/// subida, o histórico e o arquivo com nome versionado em
/// `release-project/<X.Y.Z+N>/`. Não publica nada. Não precisa de ship.yaml.
///
/// Ordem (nada do projeto é alterado antes de a build dar certo):
/// 1. confere pubspec × histórico, plataforma, assinatura e alterações sem
///    commit;
/// 2. pergunta tipo, motivo e alterações; mostra a entrada para confirmar;
/// 3. `flutter build` com a versão nova passada por argumento;
/// 4. só então: pubspec, histórico, pasta da versão (arquivo, .sha256,
///    NOTAS.md, símbolos) e .gitignore;
/// 5. commit + tag `<plataforma>/<versão>`, se pedido.
/// Se a build falhar, o texto digitado fica num rascunho para a próxima vez.
class BuildCommand extends ShipCommand {
  BuildCommand() {
    argParser
      ..addOption('type',
          allowed: bumpTypes, help: 'Tipo da versão (padrão: patch).')
      ..addOption('set-version',
          valueHelp: 'X.Y.Z',
          help: 'Versão exata em vez do tipo (avançado). Precisa ser maior ou '
              'igual à atual; o build sobe sempre.')
      ..addOption('name',
          valueHelp: 'nome',
          help: 'Nome do arquivo final, antes da versão (ex.: "Amorim PCP" → '
              '"Amorim PCP-1.0.1+9.apk"). Padrão: o name do pubspec.yaml; sem '
              'a opção, o ship pergunta.')
      ..addOption('reason', help: 'Motivo: uma frase com o porquê da build.')
      ..addMultiOption('change',
          splitCommas: false, help: 'Uma alteração (repita para várias).')
      ..addOption('history',
          defaultsTo: 'docs/historico-versoes.md',
          help: 'Histórico de versões (versionado no git).')
      ..addOption('out',
          defaultsTo: 'release-project',
          help: 'Pasta das builds (fica fora do git).')
      ..addOption('dart-define-from-file',
          valueHelp: 'arquivo', help: 'Repassado ao flutter build.')
      ..addFlag('split-per-abi',
          negatable: false, help: 'apk: um arquivo por arquitetura.')
      ..addFlag('obfuscate',
          defaultsTo: true,
          help: 'Embaralha os nomes do código; os símbolos para ler crash '
              'ficam em <out>/<versão>/symbols.')
      ..addFlag('allow-debug-signing',
          negatable: false,
          help: 'Aceita a chave de debug do Android numa versão de entrega '
              '(não instala por cima do que foi assinado em outra máquina).')
      ..addFlag('yes',
          abbr: 'y',
          negatable: false,
          help: 'Sem perguntas: o que faltar usa o padrão; sem motivo ou '
              'alterações, para com erro.')
      ..addFlag('commit',
          negatable: false,
          help: 'Com --yes: commit do pubspec e do histórico e a tag '
              '<plataforma>/<versão>.')
      ..addFlag('dry-run',
          negatable: false,
          help: 'Mostra a versão e a entrada, sem gerar nem gravar nada.');
  }

  @override
  final name = 'build';
  @override
  final description = 'Build local de Android ou iOS (sem publicar): sobe a '
      'versão, registra no histórico e guarda o arquivo como '
      'release-project/<X.Y.Z+N>/<projeto>-<X.Y.Z+N>.apk. Não precisa de '
      'ship.yaml.';
  @override
  String get invocation => 'ship build [apk|appbundle|ipa] [opções]';

  bool get _yes => argResults!['yes'] as bool;
  bool get _dryRun => argResults!['dry-run'] as bool;
  String get _historyPath => argResults!['history'] as String;
  String get _outDir => argResults!['out'] as String;
  String get _draftPath => path('.dart_tool/ship/build_draft.json');
  String get _symbolsTemp => path('.dart_tool/ship/symbols');

  @override
  Future<int> run() async {
    // 1. Conferências.
    final ProjectInfo project;
    try {
      project = ProjectInfo.detect(root);
    } on ProjectException catch (e) {
      fail(e.message);
    }
    final current = project.version == null
        ? fail('pubspec.yaml sem "version: X.Y.Z+N"')
        : AppVersion.parse('${project.version}+${project.build ?? 0}')!;

    final historyFile = File(path(_historyPath));
    final history =
        historyFile.existsSync() ? historyFile.readAsStringSync() : null;
    if (history != null) {
      final registered = registeredVersion(history);
      if (registered == null || !history.contains(versionsHeading)) {
        fail('$_historyPath não tem a linha "Versão atual do app: **...**" e '
            'a seção "$versionsHeading". Use outro arquivo com --history ou '
            'apague este para o ship criar um novo.');
      }
      if (registered != '-' && registered != '$current') {
        fail('$_historyPath registra $registered, mas o pubspec.yaml está em '
            '$current. Acerte os dois antes de gerar uma build nova.');
      }
    }

    out('${project.name} — versão atual: $current'
        '${history == null ? ' (o histórico $_historyPath será criado)' : ''}');

    final rest = argResults!.rest;
    if (rest.length > 1) fail('informe um formato só (recebi: $rest)');
    final draft = _loadDraft(current);
    final format = buildFormats[rest.isNotEmpty
        ? rest.single
        : _choose('Formato', buildFormats.keys.toList(),
            draft?['format'] as String? ?? 'apk')];
    if (format == null) {
      fail('formato inválido: ${rest.single} '
          '(aceitos: ${buildFormats.keys.join(', ')})');
    }
    _checkPlatform(format);
    if (!_dryRun && !await _uncommittedOk()) {
      out('Cancelado; faça o commit e rode de novo.');
      return 0;
    }

    // 2. Perguntas.
    final wantedArg = argResults!['set-version'] as String?;
    final String type;
    final AppVersion next;
    if (wantedArg != null) {
      if (argResults!.wasParsed('type')) {
        fail('use --type OU --set-version, não os dois');
      }
      final wanted = AppVersion.parse(wantedArg);
      if (wanted == null || wantedArg.contains('+')) {
        fail('--set-version inválido: $wantedArg (use X.Y.Z, sem "v" e sem '
            '+build: o build sobe sozinho)');
      }
      if (wanted.compareName(current) < 0) {
        fail('a versão $wantedArg é menor que a atual (${current.name})');
      }
      type = current.typeTo(wanted);
      next = AppVersion(
          wanted.major, wanted.minor, wanted.patch, current.build + 1);
      final expected = current.bump(type);
      if (expected.name != next.name) {
        warn('de ${current.name} o $type normal seria ${expected.name}, não '
            '${next.name} (número pulado ou não zerado)');
      }
    } else {
      out('');
      type = argResults!['type'] as String? ??
          _choose(
              'Tipo da versão', bumpTypes, draft?['type'] as String? ?? 'patch',
              help: bumpHelp);
      next = current.bump(type);
    }
    _checkSigning(format, type);

    final versionDir = '$_outDir/$next';
    if (Directory(path(versionDir)).existsSync()) {
      fail('$versionDir já existe: essa versão já foi gerada. Confira o '
          'pubspec.yaml e o histórico.');
    }

    final fileName = _fileName(project.name, draft?['name'] as String?);

    var reason =
        argResults!['reason'] as String? ?? draft?['reason'] as String?;
    var changes = (argResults!['change'] as List<String>).isNotEmpty
        ? argResults!['change'] as List<String>
        : (draft?['changes'] as List?)?.cast<String>();
    reason ??= _askReason(null);
    changes ??= await _askChanges(null, format);

    final date = _today();
    final ext = format.extension;
    final split = format.name == 'apk' && argResults!['split-per-abi'] as bool;
    while (true) {
      final entry = historyEntry(
          from: current,
          next: next,
          type: type,
          format: format.name,
          date: date,
          reason: reason!,
          changes: changes!);
      out('\n$current → $next ($type), ${format.name} → $versionDir/'
          '${artifactName(fileName, next, ext, abi: split ? '<abi>' : null)}'
          '\n\n$entry');
      if (_dryRun) {
        out('\n--dry-run: nada foi gerado nem gravado.');
        return 0;
      }
      if (_yes) break;
      final answer = _prompt(
              '\nGerar a build? [s = sim / e = editar o texto / N = cancelar]')
          .toLowerCase();
      if (answer.startsWith('s')) break;
      if (answer.startsWith('e')) {
        reason = _askReason(reason);
        changes = await _askChanges(changes, format);
        continue;
      }
      out('Cancelado; nada foi alterado.');
      return 0;
    }

    // 3. Build, com a versão passada direto ao Flutter.
    _saveDraft(current, type, format.name, fileName, reason, changes);
    final obfuscate = argResults!['obfuscate'] as bool;
    final symbols = Directory(_symbolsTemp);
    if (symbols.existsSync()) symbols.deleteSync(recursive: true);
    final before = _snapshot(format);
    final defines = argResults!['dart-define-from-file'] as String?;
    final ok = await _flutter([
      'build',
      format.name,
      '--release',
      '--build-name=${next.name}',
      '--build-number=${next.build}',
      if (split) '--split-per-abi',
      if (defines != null) '--dart-define-from-file=$defines',
      if (obfuscate) ...['--obfuscate', '--split-debug-info=$_symbolsTemp'],
    ]);
    if (!ok) {
      fail('a build falhou; nada foi alterado. O texto ficou guardado e será '
          'oferecido na próxima execução.');
    }
    final built = _changedOutputs(format, before);
    if (built.isEmpty) {
      fail('build concluída, mas nenhum .$ext novo em ${format.outputDir}');
    }

    // 4. Só agora: versão, histórico e pasta da versão.
    final entry = historyEntry(
        from: current,
        next: next,
        type: type,
        format: format.name,
        date: date,
        reason: reason,
        changes: changes);
    final pubspec = File(path('pubspec.yaml'));
    pubspec.writeAsStringSync(
        setVersion(pubspec.readAsStringSync(), next.name, next.build).text);
    historyFile.parent.createSync(recursive: true);
    historyFile.writeAsStringSync(insertHistoryEntry(
        history: history,
        projectName: project.name,
        entry: entry,
        next: next,
        date: date));

    final target = Directory(path(versionDir))..createSync(recursive: true);
    final saved = <String>[];
    for (final file in built) {
      final abi = split ? abiOf(p.basename(file.path)) : null;
      final name = artifactName(fileName, next, ext, abi: abi);
      file.copySync(p.join(target.path, name));
      final digest = await crypto.sha256.bind(file.openRead()).first;
      File(p.join(target.path, '$name.sha256'))
          .writeAsStringSync(sha256Line('$digest', name));
      saved.add(name);
    }
    File(p.join(target.path, 'NOTAS.md')).writeAsStringSync('$entry\n');
    if (obfuscate && symbols.existsSync()) {
      _moveDir(symbols, Directory(p.join(target.path, 'symbols')));
    }
    final gitignore = File(path('.gitignore'));
    final ignored = ignoreOutputDir(
        gitignore.existsSync() ? gitignore.readAsStringSync() : null,
        p.relative(path(_outDir), from: root));
    if (ignored != null) gitignore.writeAsStringSync(ignored);
    _deleteDraft();

    out('\nVersão $next gerada em $versionDir/:');
    for (final name in saved) {
      out('  $name');
    }
    out('Registrada em $_historyPath.'
        '${ignored != null ? ' $_outDir/ adicionada ao .gitignore.' : ''}');
    if (File(path('ship.yaml')).existsSync()) {
      final published =
          (await _git(['tag', '-l', 'v${next.name}']))?.isNotEmpty ?? false;
      final floor = next.windowsPrepareFloor(published: published);
      out('Este projeto também publica para Windows: a próxima release '
          'Windows parte de $next (ship prepare $floor ou maior'
          '${published ? '; a v${next.name} já foi publicada' : ''}).');
    }

    // 5. Commit + tag.
    final tag = buildTag(format, next);
    final files = [
      'pubspec.yaml',
      p.relative(path(_historyPath), from: root),
      if (ignored != null) '.gitignore',
    ];
    final commit = argResults!['commit'] as bool ||
        (!_yes &&
            _confirm('\nFazer commit de ${files.join(', ')} e criar a tag '
                '$tag?'));
    if (!commit) {
      out('Sem commit. Faça o commit de ${files.join(', ')}.');
      return 0;
    }
    final committed = await _git(['add', '--', ...files]) != null &&
        await _git(['commit', '-m', 'versão $next: $reason', '--', ...files]) !=
            null &&
        await _git(['tag', '-a', tag, '-m', '$next — $reason']) != null;
    if (!committed) {
      warn('commit ou tag falhou; a build e o histórico continuam gravados, '
          'faça à mão.');
      return 1;
    }
    out('\nCommit e tag $tag criados. Para enviar: '
        'git push && git push origin $tag');
    return 0;
  }

  // ---------- conferências ----------

  void _checkPlatform(BuildFormat format) {
    if (format.platform == 'ios' && !Platform.isMacOS) {
      fail('ipa só sai num Mac com Xcode: o Flutter não compila iOS no '
          '${Platform.operatingSystem}. E para instalar em outro aparelho o '
          '.ipa precisa de conta Apple Developer (perfil ad hoc ou '
          'TestFlight). Ver docs/17-build-mobile.md.');
    }
    if (!Directory(path(format.platform)).existsSync()) {
      fail('o projeto não tem a pasta ${format.platform}/. Crie com: '
          'flutter create --platforms=${format.platform} .');
    }
  }

  /// Chave de debug: recusa numa versão de entrega, avisa numa de teste.
  void _checkSigning(BuildFormat format, String type) {
    if (format.platform != 'android') return;
    for (final name in ['build.gradle.kts', 'build.gradle']) {
      final file = File(path('android/app/$name'));
      if (!file.existsSync()) continue;
      final gradle = file.readAsStringSync();
      if (!usesDebugSigning(gradle)) return;
      // Chave de release pelo key.properties, debug só sem ele (padrão para
      // o pipeline do kit): com o arquivo aqui, sai com a chave de release.
      if (hasReleaseKeyFallback(gradle) &&
          File(path('android/key.properties')).existsSync()) {
        out('Assinatura: chave de release (android/key.properties)');
        return;
      }
      final why = 'o release do Android é assinado com a chave de debug '
          '(android/app/$name). Ela é de cada máquina: um APK gerado em outro '
          'PC não instala por cima, o usuário precisa desinstalar e perde os '
          'dados. A Play Store também recusa. Configure uma keystore de '
          'release (docs/17-build-mobile.md).';
      if (type == 'build' || argResults!['allow-debug-signing'] as bool) {
        warn(why);
      } else {
        fail('$why\nPara uma build de teste use --type build; para gerar '
            'assim mesmo, --allow-debug-signing.');
      }
      return;
    }
  }

  /// Avisa dos arquivos sem commit; `false` se a pessoa cancelar.
  Future<bool> _uncommittedOk() async {
    final status = await _git(['status', '--porcelain']);
    if (status == null || status.isEmpty) return true;
    out('\nAtenção: ${status.length} arquivo(s) sem commit. Eles vão para '
        'dentro da build, mas não ficam em nenhum commit; depois não dá para '
        'saber o que foi entregue:');
    for (final line in status.take(15)) {
      out('  $line');
    }
    if (status.length > 15) out('  ... e mais ${status.length - 15}');
    return _yes || _confirm('Continuar mesmo assim?');
  }

  // ---------- alterações ----------

  /// Assuntos dos commits desde a última build desta plataforma (tag
  /// `<plataforma>/*`), senão desde a última release `v*`, senão desde o
  /// último commit no histórico; sem nada disso, os 20 últimos.
  Future<List<String>> _commitsSinceLastBuild(BuildFormat format) async {
    Future<String?> first(List<String> args) async =>
        (await _git(args))?.firstOrNull;
    final since = await first([
          'describe',
          '--tags',
          '--abbrev=0',
          '--match',
          '${format.platform}/*'
        ]) ??
        await first(['describe', '--tags', '--abbrev=0', '--match', 'v*']) ??
        await first(['log', '-1', '--format=%H', '--', _historyPath]);
    return await _git([
          'log',
          '--no-merges',
          '--format=%s',
          if (since != null) '$since..HEAD' else '-20',
        ]) ??
        const [];
  }

  String _askReason(String? current) {
    while (true) {
      final answer = _prompt(current == null
          ? 'Motivo (uma frase com o porquê da build)'
          : 'Motivo (Enter mantém "$current")');
      if (answer.isNotEmpty) return answer;
      if (current != null) return current;
    }
  }

  Future<List<String>> _askChanges(
      List<String>? current, BuildFormat format) async {
    if (current != null) {
      out('Alterações atuais:');
      for (final change in current) {
        out('  - $change');
      }
      out('Novas alterações, uma por linha (linha vazia termina; Enter '
          'direto mantém as atuais):');
      final lines = _readLines();
      return lines.isEmpty ? current : lines;
    }
    final commits = await _commitsSinceLastBuild(format);
    if (commits.isNotEmpty) {
      out('\nCommits desde a última versão:');
      for (final commit in commits) {
        out('  - $commit');
      }
    }
    while (true) {
      out('\nAlterações, uma por linha (linha vazia termina'
          '${commits.isNotEmpty ? '; Enter direto usa os commits acima' : ''}'
          '):');
      final lines = _readLines();
      if (lines.isNotEmpty) return lines;
      if (commits.isNotEmpty) return commits;
      out('Informe ao menos uma alteração.');
    }
  }

  // ---------- rascunho ----------

  Map<String, dynamic>? _loadDraft(AppVersion current) {
    final file = File(_draftPath);
    if (!file.existsSync() || _yes) return null;
    try {
      final draft = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      if (draft['from'] != '$current') return null;
      out('\nTexto da tentativa anterior (${draft['type']}, '
          '${draft['format']}):\n  Motivo: ${draft['reason']}');
      for (final change in (draft['changes'] as List).cast<String>()) {
        out('  - $change');
      }
      return _confirm('Usar este texto?') ? draft : null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// Nome do arquivo final: `--name`, senão pergunta (Enter = [suggested]
  /// do rascunho ou o name do pubspec). Com --yes, o name do pubspec.
  String _fileName(String projectName, String? suggested) {
    String check(String raw) {
      final error = artifactBaseError(raw);
      if (error != null) fail('--name inválido: $error');
      return raw.trim();
    }

    final option = argResults!['name'] as String?;
    if (option != null) return check(option);
    final fallback = suggested ?? projectName;
    if (_yes) return fallback;
    while (true) {
      final answer = _prompt('Nome do arquivo final (Enter = "$fallback")');
      if (answer.isEmpty) return fallback;
      final error = artifactBaseError(answer);
      if (error == null) return answer;
      out(error);
    }
  }

  void _saveDraft(AppVersion from, String type, String format, String name,
      String reason, List<String> changes) {
    File(_draftPath)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({
        'from': '$from',
        'type': type,
        'format': format,
        'name': name,
        'reason': reason,
        'changes': changes,
      }));
  }

  void _deleteDraft() {
    final file = File(_draftPath);
    if (file.existsSync()) file.deleteSync();
  }

  // ---------- processos e arquivos ----------

  /// Os arquivos do formato na saída do Flutter, com a data de cada um.
  Map<String, DateTime> _snapshot(BuildFormat format) {
    final dir = Directory(path(format.outputDir));
    if (!dir.existsSync()) return {};
    return {
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.${format.extension}'))
          f.path: f.lastModifiedSync(),
    };
  }

  /// O que esta build gerou: arquivo novo ou com data diferente de antes
  /// (não depende da resolução do relógio do sistema de arquivos).
  List<File> _changedOutputs(BuildFormat format, Map<String, DateTime> before) {
    final after = _snapshot(format);
    return [
      for (final MapEntry(:key, :value) in after.entries)
        if (before[key] != value) File(key),
    ]..sort((a, b) => a.path.compareTo(b.path));
  }

  /// O `flutter`. `SHIP_FLUTTER` (lista JSON: executável e argumentos) troca
  /// o comando; só para os testes do kit.
  Future<bool> _flutter(List<String> args) async {
    final override = Platform.environment['SHIP_FLUTTER'];
    final command = override == null
        ? ['flutter']
        : (jsonDecode(override) as List).cast<String>();
    out('\n> flutter ${args.join(' ')}');
    try {
      final process = await Process.start(
          command.first, [...command.skip(1), ...args],
          workingDirectory: root,
          runInShell: override == null,
          mode: ProcessStartMode.inheritStdio);
      return await process.exitCode == 0;
    } on ProcessException catch (e) {
      warn('não foi possível executar o flutter: ${e.message}');
      return false;
    }
  }

  /// Linhas da saída do git, ou `null` se ele falhar (sem repositório...).
  Future<List<String>?> _git(List<String> args) async {
    try {
      final r = await Process.run('git', args,
          workingDirectory: root, stdoutEncoding: utf8, stderrEncoding: utf8);
      if (r.exitCode != 0) return null;
      return '${r.stdout}'
          .split('\n')
          .map((l) => l.trimRight())
          .where((l) => l.isNotEmpty)
          .toList();
    } on ProcessException {
      return null;
    }
  }

  void _moveDir(Directory from, Directory to) {
    try {
      from.renameSync(to.path);
    } on FileSystemException {
      for (final f in from.listSync(recursive: true).whereType<File>()) {
        final dest = File(p.join(to.path, p.relative(f.path, from: from.path)))
          ..parent.createSync(recursive: true);
        f.copySync(dest.path);
      }
      from.deleteSync(recursive: true);
    }
  }

  // ---------- perguntas ----------

  /// Uma linha da entrada. Com --yes, ou se a entrada acabou, para com erro
  /// em vez de repetir a pergunta para sempre.
  String _prompt(String label) {
    if (_yes) {
      fail('--yes: faltou informar por opção o que seria perguntado '
          '($label: --reason, --change...)');
    }
    stdout.write('$label: ');
    final line = stdin.readLineSync(encoding: utf8);
    if (line == null) fail('a entrada terminou antes da resposta ($label)');
    return line.trim();
  }

  List<String> _readLines() {
    final lines = <String>[];
    while (true) {
      if (_yes) {
        fail('--yes: informe as alterações com --change');
      }
      final line = stdin.readLineSync(encoding: utf8);
      if (line == null || line.trim().isEmpty) return lines;
      final text = line.trim();
      lines.add(text.startsWith('- ') ? text.substring(2) : text);
    }
  }

  String _choose(String label, List<String> values, String fallback,
      {String? help}) {
    if (_yes) return fallback;
    if (help != null) out(help);
    while (true) {
      final answer =
          _prompt('$label [${values.join('/')}] ($fallback)').toLowerCase();
      if (answer.isEmpty) return fallback;
      if (values.contains(answer)) return answer;
      out('Escolha entre: ${values.join(', ')}');
    }
  }

  bool _confirm(String label) =>
      _prompt('$label [s/N]').toLowerCase().startsWith('s');

  String _today() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(now.day)}/${two(now.month)}/${now.year}';
  }
}
