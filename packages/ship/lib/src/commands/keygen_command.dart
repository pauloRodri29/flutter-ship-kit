import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../release.dart';
import 'base.dart';

/// `ship keygen` — novo par de chaves de assinatura.
///
/// - grava a PÚBLICA no arquivo de chaves do projeto (vai para o git e para o
///   app);
/// - grava pública + PRIVADA num .txt (para você guardar offline e apagar);
///   dentro do projeto, só se o git ignorar o arquivo;
/// - copia a privada para a área de transferência, espera você colar no
///   secret do GitHub e limpa a área de transferência;
/// - nunca imprime a privada no terminal.
class KeygenCommand extends ShipCommand {
  KeygenCommand() {
    argParser
      ..addOption('backup',
          help: 'Arquivo .txt com o par (padrão: chave-assinatura.local.txt '
              'na raiz, que precisa estar no .gitignore).')
      ..addFlag('replace',
          negatable: false,
          help: 'Troca TODAS as chaves públicas pela nova (1ª chave ou chave '
              'vazada).')
      ..addFlag('add',
          negatable: false,
          help: 'Acrescenta a nova ao lado das atuais (rotação planejada).')
      ..addFlag('clipboard',
          defaultsTo: true,
          help: 'Copia a privada para a área de transferência.');
  }
  @override
  final name = 'keygen';
  @override
  final description = 'Gera o par de chaves de assinatura (pública no projeto, '
      'privada só no .txt e na área de transferência).';

  @override
  Future<int> run() async {
    final c = config;
    final keysFile = File(path(c.publicKeys));
    final current =
        keysFile.existsSync() ? readPublicKeys(keysFile.path) : <String>[];
    final replace = argResults!['replace'] as bool;
    final add = argResults!['add'] as bool;
    if (replace && add) fail('use --replace OU --add');
    if (current.isNotEmpty && !replace && !add) {
      fail('${c.publicKeys} já tem ${current.length} chave(s). Escolha:\n'
          '  --replace  troca todas (chave vazada; quem tem a versão antiga '
          'instalada deixa de receber atualização e precisa reinstalar)\n'
          '  --add      acrescenta (rotação: publique uma versão com as duas, '
          'depois troque o secret)\n'
          'Detalhes: docs/02-seguranca.md, "Trocar a chave".');
    }

    final backup = File(p.absolute(root,
        argResults!['backup'] as String? ?? 'chave-assinatura.local.txt'));
    _ensureNotCommitted(backup);

    final pair = await generateKeyPair();
    final keys = replace || current.isEmpty
        ? [pair.publicKey]
        : [...current, pair.publicKey];

    keysFile.parent.createSync(recursive: true);
    final Map<String, dynamic> json = keysFile.existsSync()
        ? jsonDecode(keysFile.readAsStringSync()) as Map<String, dynamic>
        : {};
    json['keys'] = keys;
    keysFile.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(json)}\n');

    backup.parent.createSync(recursive: true);
    backup.writeAsStringSync('''
Chave de assinatura das atualizações: ${c.appName} (${c.appId})
Gerada em ${DateTime.now().toUtc().toIso8601String()}

GUARDE este arquivo fora do computador (cofre de senhas, drive pessoal) e
APAGUE daqui. Quem tiver a chave PRIVADA consegue publicar atualização que os
apps instalados aceitam.

PÚBLICA (já está em ${c.publicKeys}; pode ser vista por qualquer um):
${pair.publicKey}

PRIVADA (só no secret UPDATE_SIGNING_KEY do GitHub e neste arquivo):
${pair.privateKey}
''');

    out('Chave PÚBLICA nova: ${pair.publicKey}');
    out('  gravada em ${c.publicKeys} (${keys.length} chave(s) no total)');
    out('Par completo gravado em: ${backup.path}');

    // Só copia se der para esperar o Enter e limpar depois: sem terminal de
    // verdade (script, CI, entrada de NUL no Windows) a privada ficaria na
    // área de transferência.
    final copied = (argResults!['clipboard'] as bool) && _interactive()
        ? await _copy(pair.privateKey)
        : false;
    if (copied) {
      out('');
      out('A chave PRIVADA está na área de transferência.');
      out('Cole em GitHub > Settings > Secrets and variables > Actions > '
          'Repository secrets > UPDATE_SIGNING_KEY (crie ou "Update").');
      stdout.write('Tecle Enter depois de salvar o secret... ');
      try {
        stdin.readLineSync();
      } on StdinException {
        out('');
      }
      await _copy('');
      out('Área de transferência limpa.');
    } else {
      out('Copie a PRIVADA do arquivo acima para o secret UPDATE_SIGNING_KEY.');
    }

    out('''

Falta:
  1. Guarde ${p.basename(backup.path)} fora do computador e apague daqui.
  2. Commit de ${c.publicKeys}.
  3. A chave pública vai DENTRO do app: só builds feitos a partir de agora a
     conhecem. ${replace && current.isNotEmpty ? 'Quem tem a versão antiga instalada precisa reinstalar manualmente.' : ''}
  4. Confira o par a qualquer momento: dart run ship:ship doctor''');
    return 0;
  }

  /// Dentro do projeto, o arquivo precisa estar no .gitignore (nunca pode
  /// ir para o git por engano).
  void _ensureNotCommitted(File backup) {
    final inside = p.isWithin(root, backup.path);
    if (!inside) return;
    final ProcessResult r;
    try {
      r = Process.runSync(
          'git', ['check-ignore', '-q', p.relative(backup.path, from: root)],
          workingDirectory: root);
    } on ProcessException {
      fail('git não encontrado: não consigo garantir que ${backup.path} fica '
          'fora do git. Use --backup com um caminho fora do projeto.');
    }
    if (r.exitCode != 0) {
      fail('${p.relative(backup.path, from: root)} NÃO está no .gitignore. '
          'Rode "ship add release" (adiciona /chave-assinatura*.txt) ou use '
          '--backup fora do projeto.');
    }
  }

  /// Terminal de verdade, onde dá para ler o Enter. No Windows, entrada
  /// vinda de NUL diz `hasTerminal` = true, mas ler o modo de linha falha.
  static bool _interactive() {
    if (!stdin.hasTerminal) return false;
    try {
      stdin.lineMode;
      return true;
    } on StdinException {
      return false;
    }
  }

  /// Área de transferência do sistema. Texto vazio limpa.
  static Future<bool> _copy(String text) async {
    final candidates = Platform.isWindows
        ? [
            ['clip']
          ]
        : Platform.isMacOS
            ? [
                ['pbcopy']
              ]
            : [
                ['wl-copy'],
                ['xclip', '-selection', 'clipboard'],
                ['xsel', '--clipboard', '--input'],
              ];
    for (final cmd in candidates) {
      try {
        final proc = await Process.start(cmd.first, cmd.sublist(1),
            runInShell: Platform.isWindows);
        proc.stdin.write(text);
        await proc.stdin.close();
        if (await proc.exitCode == 0) return true;
      } on ProcessException {
        continue;
      }
    }
    return false;
  }
}
