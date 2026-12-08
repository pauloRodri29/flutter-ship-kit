import 'dart:io';

import 'package:args/command_runner.dart';

import 'commands/base.dart';
import 'commands/doctor_command.dart';
import 'commands/keygen_command.dart';
import 'commands/release_commands.dart';
import 'commands/setup_commands.dart';
import 'version.dart';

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
        stdout.writeln(kitVersion);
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
