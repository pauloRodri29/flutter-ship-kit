// Guarda as regras de segurança do pipeline (docs/02-seguranca.md). Se este
// teste falhar, alguém enfraqueceu o workflow: revise antes de mudar o teste.
import 'dart:io';

import 'package:ship/src/templates/project.dart';
import 'package:ship/src/templates/render.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const _sha = '8a709101a7571e037ca03be0635f3c03ea8699e9';

Iterable<YamlMap> _steps(YamlMap job) =>
    (job['steps'] as YamlList).cast<YamlMap>();

void main() {
  final reusableText =
      File('../../.github/workflows/windows-release.yml').readAsStringSync();
  final reusable = loadYaml(reusableText) as YamlMap;
  final callerText = render(callerWorkflowTemplate, {
    'kit_repo': 'dono/flutter-ship-kit',
    'kit_sha': _sha,
    'kit_ref': 'v0.3.0',
    'flutter_version': '3.41.4',
    'default_branch': 'main',
    'kit_docs': 'https://github.com/dono/flutter-ship-kit/blob/v0.3.0/docs',
  });
  final caller = loadYaml(callerText) as YamlMap;
  final jobs = reusable['jobs'] as YamlMap;
  final build = jobs['build'] as YamlMap;
  final publish = jobs['publish'] as YamlMap;

  test('workflow gerado chama o kit preso a um commit, com a tag em comentário',
      () {
    final job = (caller['jobs'] as YamlMap)['release'] as YamlMap;
    // Tag pode ser movida; o commit não (docs/14, seção 4).
    expect(job['uses'],
        'dono/flutter-ship-kit/.github/workflows/windows-release.yml@$_sha');
    expect(
        RegExp(
                r'^\s*uses: \S+/\.github/workflows/windows-release\.yml'
                r'@[0-9a-f]{40} # v\d+\.\d+\.\d+$',
                multiLine: true)
            .hasMatch(callerText),
        isTrue);
  });

  test('release só por tag vX.Y.Z', () {
    final on = caller['on'] as YamlMap;
    expect((on['push'] as YamlMap)['tags'], ['v*.*.*']);
    expect(on.keys, ['push']);
  });

  test('dist-repo e rtdb-url vêm de VARIÁVEIS (não de secrets)', () {
    final w =
        ((caller['jobs'] as YamlMap)['release'] as YamlMap)['with'] as YamlMap;
    expect(w['dist-repo'], r'${{ vars.UPDATE_DIST_REPO }}');
    expect(w['rtdb-url'], r'${{ vars.FIREBASE_RTDB_URL }}');
  });

  test('segredos passados um a um (nunca "inherit")', () {
    final job = (caller['jobs'] as YamlMap)['release'] as YamlMap;
    expect(job['secrets'], isA<YamlMap>());
    expect((job['secrets'] as YamlMap).keys,
        containsAll(['UPDATE_SIGNING_KEY', 'DIST_TOKEN']));
  });

  test('publicação depende do build e usa environment', () {
    expect(publish['needs'], 'build');
    expect(publish['environment'], isNotNull);
  });

  test('chave privada e token só no job de publicação', () {
    final buildText = build.toString();
    expect(buildText, isNot(contains('UPDATE_SIGNING_KEY')));
    expect(buildText, isNot(contains('DIST_TOKEN')));
  });

  test('manifesto é conferido contra as chaves públicas depois de assinar', () {
    final run = _steps(publish)
        .map((s) => s['run']?.toString() ?? '')
        .firstWhere((r) => r.contains('ship:ship sign'));
    expect(run, contains('ship:ship verify'));
    expect(run.indexOf('ship:ship sign'),
        lessThan(run.indexOf('ship:ship verify')));
  });

  test('permissões mínimas', () {
    expect(reusable['permissions'], {'contents': 'read'});
    expect(caller['permissions'], {'contents': 'read'});
  });

  test('toda action de terceiros fixada por SHA de commit', () {
    for (final job in [build, publish]) {
      for (final step in _steps(job)) {
        final uses = step['uses'] as String?;
        if (uses == null) continue;
        expect(uses, matches(RegExp(r'^[\w.-]+/[\w.-]+@[0-9a-f]{40}$')),
            reason: uses);
      }
    }
  });

  test('valores do GitHub entram nos scripts só por env (sem injeção)', () {
    for (final job in [build, publish]) {
      for (final step in _steps(job)) {
        final run = step['run'] as String?;
        if (run == null) continue;
        expect(run, isNot(contains(r'${{')), reason: step['name'].toString());
      }
    }
  });

  test('build distribuído nunca usa o modo de ensaio local', () {
    for (final text in [reusableText, callerText]) {
      expect(text, isNot(contains('REHEARSAL')));
      expect(text.toLowerCase(), isNot(contains('rehearsalurl')));
    }
  });

  test('o pipeline confere tudo antes de gastar tempo com build', () {
    final names =
        _steps(build).map((s) => '${s['name'] ?? s['uses']}').toList();
    final check = names.indexWhere((n) => n.startsWith('Conferir'));
    final buildStep = names.indexWhere((n) => n.startsWith('Build'));
    expect(check, greaterThanOrEqualTo(0));
    expect(check, lessThan(buildStep));
  });

  test('garante o unzip antes do flutter-action (imagem sem unzip: exit 127)',
      () {
    final names =
        _steps(build).map((s) => '${s['name'] ?? s['uses']}').toList();
    final unzip = names.indexWhere((n) => n.contains('unzip'));
    final flutter =
        names.indexWhere((n) => n.startsWith('subosito/flutter-action@'));
    expect(unzip, greaterThanOrEqualTo(0));
    expect(unzip, lessThan(flutter));
  });
}
