// `ship build` num projeto falso, com um `flutter` falso (SHIP_FLUTTER) que
// grava os arquivos onde o Flutter gravaria.
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _pubspec = '''
name: demo
description: app de teste
version: 1.0.0+1

environment:
  sdk: ^3.5.0

dependencies:
  flutter:
    sdk: flutter
''';

const _gradleDebug = '''
android {
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
''';

const _gradleRelease = '''
android {
    signingConfigs {
        create("release") {
            keyAlias = "upload"
        }
    }
    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}
''';

const _fakeFlutter = r'''
import 'dart:io';

void main(List<String> args) {
  File('.dart_tool/fake_flutter_args.txt')
    ..createSync(recursive: true)
    ..writeAsStringSync(args.join('\n'));
  if (Platform.environment['FAKE_FAIL'] == '1') exit(1);
  final format = args[1];
  final split = args.contains('--split-per-abi');
  const prefix = '--split-debug-info=';
  final symbols = args.where((a) => a.startsWith(prefix)).firstOrNull;
  if (symbols != null) {
    File('${symbols.substring(prefix.length)}/app.android-arm64.symbols')
      ..createSync(recursive: true)
      ..writeAsStringSync('simbolos');
  }
  final dir = format == 'apk'
      ? 'build/app/outputs/flutter-apk'
      : 'build/app/outputs/bundle/release';
  final names = format == 'apk'
      ? split
          ? ['app-arm64-v8a-release.apk', 'app-armeabi-v7a-release.apk']
          : ['app-release.apk']
      : ['app-release.aab'];
  for (final name in names) {
    File('$dir/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync('$format $name ${DateTime.now().microsecondsSinceEpoch}');
  }
}
''';

void main() {
  final shipBin = p.absolute('bin', 'ship.dart');
  late Directory dir;
  late String fakeFlutter;

  Future<ProcessResult> ship(List<String> args, {bool fail = false}) =>
      Process.run(Platform.resolvedExecutable, [shipBin, 'build', ...args],
          workingDirectory: dir.path,
          environment: {
            'SHIP_FLUTTER':
                jsonEncode([Platform.resolvedExecutable, fakeFlutter]),
            if (fail) 'FAKE_FAIL': '1',
          },
          stdoutEncoding: utf8,
          stderrEncoding: utf8);

  String read(String rel) => File(p.join(dir.path, rel)).readAsStringSync();
  bool exists(String rel) => File(p.join(dir.path, rel)).existsSync();
  void write(String rel, String text) => File(p.join(dir.path, rel))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
  Future<String> git(List<String> args) async {
    final r = await Process.run('git', args,
        workingDirectory: dir.path, stdoutEncoding: utf8);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return '${r.stdout}'.trim();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ship_build_');
    final tool = await Directory.systemTemp.createTemp('ship_fake_flutter_');
    fakeFlutter = p.join(tool.path, 'flutter.dart');
    File(fakeFlutter).writeAsStringSync(_fakeFlutter);
    write('pubspec.yaml', _pubspec);
    write('.gitignore', '.dart_tool/\nbuild/\n');
    write('android/app/build.gradle.kts', _gradleRelease);
    await git(['init', '-q']);
    await git(['config', 'user.email', 'teste@example.com']);
    await git(['config', 'user.name', 'Teste']);
    await git(['config', 'core.autocrlf', 'false']);
    await git(['add', '-A']);
    await git(['commit', '-q', '-m', 'inicial']);
  });

  tearDown(() => dir.delete(recursive: true));

  test('--dry-run mostra a versão e a entrada, sem gravar nada', () async {
    final r = await ship([
      'apk',
      '--type',
      'minor',
      '--reason',
      'Leitura',
      '--change',
      'Tela nova',
      '--name',
      'demo',
      '--dry-run'
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(
        r.stdout,
        contains('1.0.0+1 → 1.1.0+2 (minor), apk → '
            'release-project/1.1.0+2/demo-1.1.0+2.apk'));
    expect(r.stdout, contains('**Motivo:** Leitura'));
    expect(read('pubspec.yaml'), _pubspec);
    expect(exists('.dart_tool/fake_flutter_args.txt'), isFalse);
  });

  test('build completa: pasta da versão, histórico, pubspec, commit e tag',
      () async {
    final r = await ship([
      'apk',
      '--yes',
      '--commit',
      '--reason',
      'Cores novas',
      '--change',
      'Tema',
      '--change',
      'Bordas'
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');

    final args = read('.dart_tool/fake_flutter_args.txt').split('\n');
    expect(
        args,
        containsAll([
          'build',
          'apk',
          '--release',
          '--build-name=1.0.1',
          '--build-number=2',
          '--obfuscate'
        ]));

    const v = 'release-project/1.0.1+2';
    expect(exists('$v/demo-1.0.1+2.apk'), isTrue);
    final digest = crypto.sha256.convert(
        File(p.join(dir.path, v, 'demo-1.0.1+2.apk')).readAsBytesSync());
    expect(read('$v/demo-1.0.1+2.apk.sha256'), '$digest  demo-1.0.1+2.apk\n');
    expect(read('$v/NOTAS.md'), contains('**Motivo:** Cores novas'));
    expect(exists('$v/symbols/app.android-arm64.symbols'), isTrue);
    expect(exists('.dart_tool/ship/symbols'), isFalse);

    expect(read('pubspec.yaml'), contains('version: 1.0.1+2'));
    final history = read('docs/historico-versoes.md');
    expect(history, contains('Versão atual do app: **1.0.1+2**'));
    expect(history, contains('- Tema\n- Bordas'));
    expect(read('.gitignore'), contains('/release-project/'));

    expect(await git(['tag', '--list']), 'android/1.0.1+2');
    expect(
        await git(['log', '-1', '--format=%s']), 'versão 1.0.1+2: Cores novas');
    expect(await git(['status', '--porcelain']), isEmpty);

    // Segunda build: parte da nova, commits desde a tag android/.
    final r2 = await ship([
      'appbundle',
      '--yes',
      '--type',
      'build',
      '--reason',
      'Teste',
      '--change',
      'x',
      '--no-obfuscate'
    ]);
    expect(r2.exitCode, 0, reason: '${r2.stderr}');
    expect(exists('release-project/1.0.1+3/demo-1.0.1+3.aab'), isTrue);
    expect(read('.dart_tool/fake_flutter_args.txt'),
        isNot(contains('--obfuscate')));
    final h2 = read('docs/historico-versoes.md');
    expect(h2.indexOf('### 1.0.1+3'), lessThan(h2.indexOf('### 1.0.1+2')));
  });

  test('--split-per-abi: um arquivo por arquitetura', () async {
    final r = await ship(
        ['apk', '--yes', '--split-per-abi', '--reason', 'r', '--change', 'c']);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(
        exists('release-project/1.0.1+2/demo-1.0.1+2-arm64-v8a.apk'), isTrue);
    expect(
        exists('release-project/1.0.1+2/demo-1.0.1+2-armeabi-v7a.apk'), isTrue);
  });

  test('build que falha não altera nada e guarda o rascunho', () async {
    final r = await ship(
        ['apk', '--yes', '--reason', 'Motivo guardado', '--change', 'c'],
        fail: true);
    expect(r.exitCode, 1);
    expect(r.stderr, contains('a build falhou; nada foi alterado'));
    expect(read('pubspec.yaml'), _pubspec);
    expect(exists('docs/historico-versoes.md'), isFalse);
    expect(
        Directory(p.join(dir.path, 'release-project')).existsSync(), isFalse);
    expect(
        read('.dart_tool/ship/build_draft.json'), contains('Motivo guardado'));
  });

  test('chave de debug: recusa entrega, aceita build de teste', () async {
    write('android/app/build.gradle.kts', _gradleDebug);
    final refused =
        await ship(['apk', '--yes', '--reason', 'r', '--change', 'c']);
    expect(refused.exitCode, 1);
    expect(refused.stderr, contains('chave de debug'));
    expect(refused.stderr, contains('--type build'));

    final test = await ship(
        ['apk', '--yes', '--type', 'build', '--reason', 'r', '--change', 'c']);
    expect(test.exitCode, 0, reason: '${test.stderr}');
    expect(test.stderr, contains('AVISO: o release do Android'));
    expect(read('pubspec.yaml'), contains('version: 1.0.0+2'));
  });

  test('recusa: histórico fora do pubspec, versão menor, --yes sem motivo',
      () async {
    write('docs/historico-versoes.md',
        'Versão atual do app: **0.9.0+1** de **01/01/2026**\n\n## Versões\n');
    final mismatch =
        await ship(['apk', '--dry-run', '--reason', 'r', '--change', 'c']);
    expect(mismatch.exitCode, 1);
    expect(mismatch.stderr, contains('registra 0.9.0+1'));
    File(p.join(dir.path, 'docs/historico-versoes.md')).deleteSync();

    final lower = await ship(['apk', '--dry-run', '--set-version', '0.9.0']);
    expect(lower.exitCode, 1);
    expect(lower.stderr, contains('menor que a atual'));

    final noReason = await ship(['apk', '--yes', '--change', 'c']);
    expect(noReason.exitCode, 1);
    expect(noReason.stderr, contains('--yes: faltou'));
  });

  test('--set-version: tipo deduzido e aviso de número pulado', () async {
    final r = await ship([
      'apk',
      '--dry-run',
      '--name',
      'demo',
      '--set-version',
      '1.0.3',
      '--reason',
      'r',
      '--change',
      'c'
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(r.stdout, contains('1.0.0+1 → 1.0.3+2 (patch)'));
    expect(r.stderr, contains('seria 1.0.1'));
  });

  test('--name troca o nome do arquivo; inválido é recusado', () async {
    final r = await ship([
      'apk',
      '--yes',
      '--name',
      'Amorim PCP',
      '--reason',
      'r',
      '--change',
      'c'
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(exists('release-project/1.0.1+2/Amorim PCP-1.0.1+2.apk'), isTrue);
    expect(read('release-project/1.0.1+2/Amorim PCP-1.0.1+2.apk.sha256'),
        endsWith('  Amorim PCP-1.0.1+2.apk\n'));

    final bad = await ship([
      'apk',
      '--dry-run',
      '--name',
      'a/b',
      '--type',
      'patch',
      '--reason',
      'r',
      '--change',
      'c'
    ]);
    expect(bad.exitCode, 1);
    expect(bad.stderr, contains('--name inválido'));
  });

  test('sem --name: pergunta, Enter usa o name do pubspec', () async {
    Future<String> interactive(String input) async {
      final process = await Process.start(
          Platform.resolvedExecutable, [shipBin, 'build', '--dry-run'],
          workingDirectory: dir.path);
      process.stdin.write(input);
      await process.stdin.close();
      final out = await process.stdout.transform(utf8.decoder).join();
      expect(await process.exitCode, 0);
      return out;
    }

    // formato, tipo, nome, motivo, alterações (Enter = commits).
    final typed = await interactive('\n\nMeu App\nmotivo\n\n');
    expect(typed, contains('Nome do arquivo final (Enter = "demo")'));
    expect(typed, contains('release-project/1.0.1+2/Meu App-1.0.1+2.apk'));

    final kept = await interactive('\n\n\nmotivo\n\n');
    expect(kept, contains('release-project/1.0.1+2/demo-1.0.1+2.apk'));
  });

  test('ipa fora do Mac: recusa explicando', () async {
    final r = await ship(['ipa', '--dry-run']);
    expect(r.exitCode, 1);
    expect(r.stderr, contains('só sai num Mac com Xcode'));
  }, skip: Platform.isMacOS ? 'no Mac o ipa é permitido' : false);
}
