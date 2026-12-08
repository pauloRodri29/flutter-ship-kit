import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';

import '../config.dart';

/// Erro esperado: mensagem clara, código de saída 1, sem stack trace.
class ShipException implements Exception {
  final String message;
  final int exitCode;
  const ShipException(this.message, {this.exitCode = 1});
  @override
  String toString() => message;
}

Never fail(String message) => throw ShipException(message);

abstract class ShipCommand extends Command<int> {
  ShipCommand() {
    argParser.addOption('root',
        help: 'Raiz do projeto Flutter (padrão: pasta atual).');
  }

  String get root => p.normalize(
      p.absolute(argResults?['root'] as String? ?? Directory.current.path));

  ShipConfig get config {
    try {
      return ShipConfig.load(root);
    } on ShipConfigException catch (e) {
      fail(e.toString());
    }
  }

  String path(String relative) => p.join(root, relative);

  void out(String line) => stdout.writeln(line);
  void warn(String line) => stderr.writeln('AVISO: $line');

  String option(String name) {
    final v = argResults?[name] as String?;
    if (v == null || v.trim().isEmpty) {
      throw UsageException('faltou --$name', usage);
    }
    return v.trim();
  }

  /// Versão X.Y.Z do primeiro argumento posicional ou de --version.
  Version versionArg() {
    final rest = argResults?.rest ?? const [];
    String? raw;
    if (rest.isNotEmpty) {
      raw = rest.first;
    } else if (argParser.options.containsKey('version')) {
      raw = argResults?['version'] as String?;
    }
    if (raw == null) throw UsageException('informe a versão X.Y.Z', usage);
    if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(raw)) {
      fail('versão inválida: $raw (use X.Y.Z, sem "v" e sem +build)');
    }
    return Version.parse(raw);
  }

  Map<String, dynamic> readNotes(String file) {
    final f = File(file);
    if (!f.existsSync()) {
      fail('notas da versão não encontradas: ${p.relative(file, from: root)} '
          '(crie com: dart run ship:ship prepare X.Y.Z)');
    }
    try {
      final json = jsonDecode(f.readAsStringSync());
      if (json is! Map<String, dynamic>) {
        fail('$file precisa ser um objeto JSON');
      }
      return json;
    } on FormatException catch (e) {
      fail('JSON inválido em $file: ${e.message}');
    }
  }

  /// Chaves públicas do arquivo do ship.yaml (release.public_keys).
  List<String> readPublicKeys(String file) {
    final f = File(file);
    if (!f.existsSync()) {
      fail('arquivo de chaves públicas não existe: $file '
          '(rode: dart run ship:ship add release)');
    }
    try {
      final keys =
          (jsonDecode(f.readAsStringSync())['keys'] as List).cast<String>();
      return keys;
    } catch (e) {
      fail('$file inválido (esperado {"keys": ["..."]}): $e');
    }
  }

  /// Chave privada (só por variável de ambiente, nunca por argumento: não
  /// aparece em log nem no histórico do shell).
  String signingKey() {
    final key = Platform.environment['UPDATE_SIGNING_KEY'];
    if (key == null || key.trim().isEmpty) {
      fail('UPDATE_SIGNING_KEY ausente. No GitHub: secret do repositório. '
          'Local: defina a variável de ambiente só nesta sessão.');
    }
    return key.trim();
  }
}
