/// Gravação dos arquivos gerados, segura para rodar de novo.
///
/// Cada arquivo gerado tem o SHA-256 registrado em `.ship/generated.json`
/// (vai para o git). Ao gerar de novo:
/// - não existe → cria;
/// - igual ao registrado (ninguém mexeu) → atualiza para o modelo novo;
/// - diferente (você editou) → NÃO toca, avisa; `--force` sobrescreve
///   (guardando uma cópia `.bak`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

enum WriteResult {
  created,
  updated,
  unchanged,
  skipped,
  wouldCreate,
  wouldUpdate
}

class GeneratedFiles {
  static const lockPath = '.ship/generated.json';

  final String root;
  final bool dryRun;
  final bool force;
  final void Function(String line) log;
  final Map<String, String> _hashes;
  final results = <String, WriteResult>{};

  GeneratedFiles._(this.root, this.dryRun, this.force, this.log, this._hashes);

  factory GeneratedFiles(String root,
      {bool dryRun = false,
      bool force = false,
      void Function(String line)? log}) {
    final lock = File(p.join(root, lockPath));
    var hashes = <String, String>{};
    if (lock.existsSync()) {
      try {
        hashes = (jsonDecode(lock.readAsStringSync())['files'] as Map)
            .cast<String, String>();
      } catch (_) {
        // registro corrompido: trata tudo como "editado" (não sobrescreve)
      }
    }
    return GeneratedFiles._(root, dryRun, force, log ?? stdout.writeln, hashes);
  }

  static String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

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
      final current = hashOf(file.readAsBytesSync());
      if (current == hash) {
        _hashes[relative] = hash;
        result = WriteResult.unchanged;
      } else if (_hashes[relative] == current || force) {
        result = dryRun ? WriteResult.wouldUpdate : WriteResult.updated;
        if (!dryRun && _hashes[relative] != current) {
          file.copySync('${file.path}.bak');
        }
      } else {
        result = WriteResult.skipped;
      }
    }

    if (result == WriteResult.created || result == WriteResult.updated) {
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes);
      _hashes[relative] = hash;
    }
    results[relative] = result;
    log(_describe(relative, result));
    return result;
  }

  /// Arquivo que só deve ser criado (ex.: notas, chaves): se existir, não
  /// mexe nunca, nem com `--force`.
  WriteResult createOnly(String relative, String content) {
    final file = File(p.join(root, relative));
    final WriteResult result;
    if (file.existsSync()) {
      result = WriteResult.unchanged;
    } else if (dryRun) {
      result = WriteResult.wouldCreate;
    } else {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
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
              'saber se você o editou. Mantenha no git.',
          'files': sorted,
        })}\n');
  }

  bool get anySkipped => results.values.contains(WriteResult.skipped);

  static String _describe(String path, WriteResult r) => switch (r) {
        WriteResult.created => '  + criado      $path',
        WriteResult.updated => '  ~ atualizado  $path',
        WriteResult.unchanged => '  = sem mudança $path',
        WriteResult.skipped =>
          '  ! mantido     $path (você editou; --force sobrescreve com .bak)',
        WriteResult.wouldCreate => '  + criaria     $path',
        WriteResult.wouldUpdate => '  ~ atualizaria $path',
      };
}
