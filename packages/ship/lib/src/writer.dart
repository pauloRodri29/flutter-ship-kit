/// Gravação dos arquivos que o ship escreve, segura para rodar de novo.
///
/// Três tipos de arquivo (docs/14-biblioteca-e-geracao.md, seção 2):
/// - **gerado** ([GeneratedFiles.write]): o ship escreve o arquivo inteiro e
///   rodar de novo **substitui sempre**, mesmo editado. O SHA-256 de cada um
///   fica em `.ship/generated.json` (vai para o git) só para detectar edição
///   e avisar; o git é o histórico (sem `.bak`);
/// - **seu** ([GeneratedFiles.createOnly]): criado uma vez, se não existir,
///   e nunca mais tocado;
/// - **alterado**: mudanças pontuais em arquivos do projeto (`patches.dart`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

enum WriteResult {
  created,
  updated,

  /// Gerado que tinha edição à mão: substituído (o aviso lista).
  replaced,
  unchanged,
  wouldCreate,
  wouldUpdate,
  wouldReplace,
}

class GeneratedFiles {
  static const lockPath = '.ship/generated.json';

  final String root;
  final bool dryRun;

  /// `kit.ref` e o commit do `ship` no `pubspec.lock` usados na geração
  /// (vazio se o lock ainda não tem o `ship`). Vão para o registro.
  final String kitRef;
  final String kitCommit;
  final void Function(String line) log;
  final Map<String, String> _hashes;
  final results = <String, WriteResult>{};

  GeneratedFiles._(this.root, this.dryRun, this.kitRef, this.kitCommit,
      this.log, this._hashes);

  factory GeneratedFiles(String root,
      {bool dryRun = false,
      String kitRef = '',
      String kitCommit = '',
      void Function(String line)? log}) {
    return GeneratedFiles._(root, dryRun, kitRef, kitCommit,
        log ?? stdout.writeln, registeredHashes(root));
  }

  /// Hashes gravados em `.ship/generated.json` (vazio se não existe ou está
  /// ilegível: aí todo gerado diferente do modelo conta como editado).
  static Map<String, String> registeredHashes(String root) {
    final lock = File(p.join(root, lockPath));
    if (!lock.existsSync()) return {};
    try {
      return (jsonDecode(lock.readAsStringSync())['files'] as Map)
          .cast<String, String>();
    } catch (_) {
      return {};
    }
  }

  /// Hash do conteúdo sem contar o fim de linha (CRLF conta como LF). Com
  /// `core.autocrlf=true` o git troca um pelo outro no checkout, e isso não é
  /// edição.
  static String hashOf(List<int> bytes) =>
      sha256.convert(_withLf(bytes)).toString();

  /// [bytes] batem com o hash [registered]: o de [hashOf] ou o dos bytes
  /// exatos (registros gravados até a 0.3.0).
  static bool matches(List<int> bytes, String? registered) =>
      registered != null &&
      (hashOf(bytes) == registered ||
          sha256.convert(bytes).toString() == registered);

  static List<int> _withLf(List<int> bytes) => [
        for (var i = 0; i < bytes.length; i++)
          if (!(bytes[i] == 0x0D &&
              i + 1 < bytes.length &&
              bytes[i + 1] == 0x0A))
            bytes[i]
      ];

  /// Grava [content] em [relative] (com `/`). [bom]: UTF-8 com BOM (exigido
  /// por scripts PowerShell 5.1 e arquivos do Inno Setup com acento).
  WriteResult write(String relative, String content, {bool bom = false}) {
    final file = File(p.join(root, relative));
    final bytes = <int>[
      if (bom) ...[0xEF, 0xBB, 0xBF],
      ...utf8.encode(content)
    ];
    final hash = hashOf(bytes);

    WriteResult result;
    if (!file.existsSync()) {
      result = dryRun ? WriteResult.wouldCreate : WriteResult.created;
    } else {
      final currentBytes = file.readAsBytesSync();
      if (hashOf(currentBytes) == hash) {
        // Igual ao modelo (talvez com outro fim de linha, do git): não regrava.
        _hashes[relative] = hash;
        result = WriteResult.unchanged;
      } else if (matches(currentBytes, _hashes[relative])) {
        result = dryRun ? WriteResult.wouldUpdate : WriteResult.updated;
      } else {
        result = dryRun ? WriteResult.wouldReplace : WriteResult.replaced;
      }
    }

    if (!dryRun && result != WriteResult.unchanged) {
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes);
      _hashes[relative] = hash;
    }
    results[relative] = result;
    log(_describe(relative, result));
    return result;
  }

  /// Arquivo seu (ex.: notas, chaves, `criterios.dart`): se existir, não
  /// mexe nunca. [bom]: como no [write].
  WriteResult createOnly(String relative, String content, {bool bom = false}) {
    final file = File(p.join(root, relative));
    final WriteResult result;
    if (file.existsSync()) {
      result = WriteResult.unchanged;
    } else if (dryRun) {
      result = WriteResult.wouldCreate;
    } else {
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync([
        if (bom) ...[0xEF, 0xBB, 0xBF],
        ...utf8.encode(content)
      ]);
      result = WriteResult.created;
    }
    results[relative] = result;
    log(_describe(relative, result));
    return result;
  }

  /// Grava o registro. Chame no fim do comando.
  void save() {
    if (dryRun) return;
    final lock = File(p.join(root, lockPath));
    lock.parent.createSync(recursive: true);
    final sorted = Map.fromEntries(
        _hashes.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
    lock.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert({
          'comment': 'Gerado pelo ship: hash de cada arquivo gerado, para '
              'avisar quando um foi editado à mão (o ship o substitui). '
              'Mantenha no git.',
          'kit_ref': kitRef,
          'kit_commit': kitCommit,
          'files': sorted,
        })}\n');
  }

  /// Gerados que tinham edição à mão e foram (ou, no `--dry-run`, seriam)
  /// substituídos.
  List<String> get replacedEdits => [
        for (final MapEntry(:key, :value) in results.entries)
          if (value == WriteResult.replaced ||
              value == WriteResult.wouldReplace)
            key
      ];

  static String _describe(String path, WriteResult r) => switch (r) {
        WriteResult.created => '  + criado      $path',
        WriteResult.updated => '  ~ atualizado  $path',
        WriteResult.replaced => '  ~ substituído $path (havia edição sua)',
        WriteResult.unchanged => '  = sem mudança $path',
        WriteResult.wouldCreate => '  + criaria     $path',
        WriteResult.wouldUpdate => '  ~ atualizaria $path',
        WriteResult.wouldReplace => '  ~ substituiria $path (havia edição sua)',
      };
}
