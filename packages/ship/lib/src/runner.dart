import 'dart:io';

import 'package:args/command_runner.dart';

import 'commands/base.dart';
import 'commands/doctor_command.dart';
import 'commands/keygen_command.dart';
import 'commands/release_commands.dart';
import 'commands/setup_commands.dart';
import 'project.dart';
import 'version.dart';

/// O kit que o projeto em [root] usa, lido do `ship` no `pubspec.lock`
/// (`ship --version`). `null` fora de um projeto com o `ship` no lock.
String? projectKitLine(String root) {
  final locked = lockedPackage(root, 'ship');
  if (locked == null) return null;
  final commit = locked.commit;
  return switch (locked.source) {
    'git' => 'kit do projeto (pubspec.lock): ${locked.ref ?? '?'}'
        '${commit != null && commit.length >= 7 ? ', commit ${commit.substring(0, 7)}' : ''}',
    'path' => 'kit do projeto (pubspec.lock): por path (cópia local, fora '
        'de uma tag)',
    final other => 'kit do projeto (pubspec.lock): fonte $other',
  };
}

class ShipRunner extends CommandRunner<int> {
  ShipRunner()
      : super(
            'ship',
            'flutter-ship-kit $kitVersion: release Windows com atualização '
                'interna.\n\n'
                'Configurar um projeto: init → add release → add updater → '
                'keygen → doctor.\n'
                'Cada release: prepare X.Y.Z → commit → tag vX.Y.Z.') {
    argParser.addFlag('version',
        negatable: false, help: 'Mostra a versão do kit.');
    addCommand(InitCommand());
    addCommand(AddCommand());
    addCommand(KeygenCommand());
    addCommand(DoctorCommand());
    addCommand(PrepareCommand());
    addCommand(CheckNotesCommand());
    addCommand(ManifestCommand());
    addCommand(SignCommand());
    addCommand(VerifyCommand());
    addCommand(PublicKeyCommand());
    addCommand(CiCheckCommand());
  }

  @override
  Future<int> run(Iterable<String> args) async {
    try {
      final results = parse(args);
      if (results['version'] as bool) {
        // 1ª linha: só a versão (scripts leem). Depois, o kit do projeto.
        stdout.writeln(kitVersion);
        final project = projectKitLine(Directory.current.path);
        if (project != null) stdout.writeln(project);
        return 0;
      }
      return await runCommand(results) ?? 0;
    } on UsageException catch (e) {
      stderr.writeln('${e.message}\n\n${e.usage}');
      return 64;
    } on ShipException catch (e) {
      stderr.writeln('ERRO: ${e.message}');
      return e.exitCode;
    }
  }
}
