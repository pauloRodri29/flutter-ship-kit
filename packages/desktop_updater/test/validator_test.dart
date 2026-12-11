import 'dart:convert';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late TestKeys keys;
  late UpdaterConfig config;

  setUpAll(() async {
    keys = await TestKeys.create();
    config = testConfig(publicKey: keys.publicKey);
  });

  Future<UpdateCandidate?> run(List<int> bytes,
      {UpdaterConfig? cfg, String? signature}) async {
    return validateManifest(
      manifestBytes: bytes,
      signature: signature ?? await keys.sign(bytes),
      config: cfg ?? config,
    );
  }

  Matcher rejected(RejectionReason reason) => throwsA(
      isA<UpdateRejectedException>().having((e) => e.reason, 'reason', reason));

  group('assinatura', () {
    test('manifesto válido e mais novo vira candidato', () async {
      final c = await run(manifestBytes());
      expect(c, isNotNull);
      expect(c!.version.toString(), '1.1.0');
      expect(c.architecture, 'x64');
      expect(c.urgency, UpdateUrgency.normal);
      expect(c.belowMinimum, isFalse);
    });

    test('um byte alterado depois de assinar é recusado', () async {
      final bytes = manifestBytes();
      final sig = await keys.sign(bytes);
      final tampered = utf8
          .encode(utf8.decode(bytes).replaceFirst('"normal"', '"critical"'));
      expect(run(tampered, signature: sig),
          rejected(RejectionReason.badSignature));
    });

    test('assinatura de outra chave é recusada', () async {
      final other = await TestKeys.create();
      final bytes = manifestBytes();
      expect(run(bytes, signature: await other.sign(bytes)),
          rejected(RejectionReason.badSignature));
    });

    test('assinatura vazia ou lixo é recusada', () async {
      expect(run(manifestBytes(), signature: ''),
          rejected(RejectionReason.badSignature));
      expect(run(manifestBytes(), signature: 'não é base64!'),
          rejected(RejectionReason.badSignature));
    });

    test('rotação: aceita qualquer chave da lista', () async {
      final nova = await TestKeys.create();
      final cfg = testConfig(
          publicKey: '', publicKeys: [keys.publicKey, nova.publicKey]);
      final bytes = manifestBytes();
      expect(await run(bytes, cfg: cfg, signature: await nova.sign(bytes)),
          isNotNull);
    });

    test('JSON quebrado mas assinado é recusado como formato', () async {
      expect(run(utf8.encode('{"schema": 1')),
          rejected(RejectionReason.badFormat));
    });

    test('schema desconhecido é recusado', () async {
      expect(
          run(manifestBytes(schema: 2)), rejected(RejectionReason.badFormat));
    });

    test('urgência desconhecida é recusada', () async {
      expect(run(manifestBytes(urgency: 'agora')),
          rejected(RejectionReason.badFormat));
    });

    test('auto_open: padrão false, lê true e recusa tipo errado', () async {
      expect((await run(manifestBytes()))!.manifest.autoOpen, isFalse);
      expect(
          (await run(manifestBytes(extra: {'auto_open': true})))!
              .manifest
              .autoOpen,
          isTrue);
      expect(run(manifestBytes(extra: {'auto_open': 'sim'})),
          rejected(RejectionReason.badFormat));
    });

    test('campos novos são ignorados (compatível com pipeline futuro)',
        () async {
      expect(await run(manifestBytes(extra: {'rollout': 50})), isNotNull);
    });
  });

  group('histórico (versões puladas)', () {
    Map<String, Object> entry(String version,
            {String urgency = 'normal',
            List<String> notes = const ['nota'],
            List<Map<String, String>> warnings = const []}) =>
        {
          'version': version,
          'urgency': urgency,
          'notes': notes,
          'warnings': warnings,
        };

    test('sem history: nada pulado e urgência da versão nova', () async {
      final c = (await run(manifestBytes(version: '1.3.0')))!;
      expect(c.manifest.history, isEmpty);
      expect(c.skipped, isEmpty);
      expect(c.urgency, UpdateUrgency.normal);
      expect(c.urgencyRaisedBy, isNull);
    });

    test('pulados: só entre a instalada e a nova, da mais nova à mais antiga',
        () async {
      final c = (await run(manifestBytes(version: '1.3.0', extra: {
        'history': [
          entry('0.9.0'),
          entry('1.0.0'),
          entry('1.1.0'),
          entry('1.2.0'),
          entry('1.3.0'),
        ],
      })))!;
      expect(c.manifest.history.map((e) => '${e.version}'),
          ['1.3.0', '1.2.0', '1.1.0', '1.0.0', '0.9.0']);
      expect(c.skipped.map((e) => '${e.version}'), ['1.2.0', '1.1.0']);
      expect(c.installer.url.path, endsWith('App-Setup-1.3.0.exe'));
    });

    test('urgência efetiva é a maior entre a nova e as puladas', () async {
      final c = (await run(manifestBytes(version: '1.3.0', extra: {
        'history': [
          entry('1.2.0', urgency: 'urgent'),
          entry('1.1.0', urgency: 'critical'),
          entry('0.9.0', urgency: 'critical'),
        ],
      })))!;
      expect(c.manifest.urgency, UpdateUrgency.normal);
      expect(c.urgency, UpdateUrgency.critical);
      expect(c.urgencyRaisedBy!.version.toString(), '1.1.0');

      // Já instalada a 1.1.0: a critical dela não conta mais.
      final cfg =
          testConfig(publicKey: keys.publicKey, currentVersion: '1.1.0');
      final d = (await run(
          manifestBytes(version: '1.3.0', extra: {
            'history': [
              entry('1.2.0', urgency: 'urgent'),
              entry('1.1.0', urgency: 'critical'),
            ],
          }),
          cfg: cfg))!;
      expect(d.urgency, UpdateUrgency.urgent);
      expect(d.urgencyRaisedBy!.version.toString(), '1.2.0');
    });

    test('check de versão pulada não pede confirmação', () async {
      final c = (await run(manifestBytes(version: '1.3.0', extra: {
        'history': [
          entry('1.2.0', warnings: [
            {'level': 'check', 'text': 'Confira o leitor'},
          ]),
        ],
      })))!;
      expect(c.skipped.single.warnings.single.level, WarningLevel.check);
      expect(c.manifest.requiresAcknowledgement, isFalse);
    });

    test('entrada inválida é ignorada sem recusar o manifesto', () async {
      final c = (await run(manifestBytes(version: '1.3.0', extra: {
        'history': [
          entry('1.2.0'),
          entry('não-é-versão'),
          entry('1.1.5', urgency: 'altíssima'),
          {'version': '1.1.4', 'urgency': 'normal', 'notes': 'texto'},
          entry('1.1.3', warnings: [
            {'level': 'grave', 'text': 'x'},
          ]),
          'lixo',
        ],
      })))!;
      expect(c.skipped.map((e) => '${e.version}'), ['1.2.0']);
      expect(
          (await run(manifestBytes(extra: {'history': 'lixo'})))!
              .manifest
              .history,
          isEmpty);
    });
  });

  group('app, canal e versão', () {
    test('outro app_id é recusado', () async {
      expect(run(manifestBytes(appId: 'com.outro')),
          rejected(RejectionReason.wrongApp));
    });

    test('outro canal é recusado', () async {
      expect(run(manifestBytes(channel: 'beta')),
          rejected(RejectionReason.wrongChannel));
    });

    test('mesma versão e build: sem atualização', () async {
      expect(await run(manifestBytes(version: '1.0.0', build: 8)), isNull);
    });

    test('downgrade: sem atualização', () async {
      expect(await run(manifestBytes(version: '0.9.0', build: 99)), isNull);
    });

    test('mesma versão com build maior: atualiza', () async {
      expect(await run(manifestBytes(version: '1.0.0', build: 9)), isNotNull);
    });

    test('min_supported_version acima da instalada marca belowMinimum',
        () async {
      final c = await run(manifestBytes(minSupported: '1.1.0'));
      expect(c!.belowMinimum, isTrue);
      expect(const UrgencyPolicies().of(c.urgency, belowMinimum: true),
          same(const UrgencyPolicies().critical));
    });
  });

  group('arquitetura e URL', () {
    Map<String, Object> inst(String url) =>
        {'url': url, 'size': 10, 'sha256': '0' * 64};
    const ok = 'https://github.com/dono/dist/releases/download/v1.1.0/A.exe';

    test('ARM sem build arm64 cai para x64', () async {
      final cfg = testConfig(
          publicKey: keys.publicKey, architectures: ['arm64', 'x64']);
      final c = await run(manifestBytes(), cfg: cfg);
      expect(c!.architecture, 'x64');
    });

    test('ARM prefere arm64 quando existe', () async {
      final cfg = testConfig(
          publicKey: keys.publicKey, architectures: ['arm64', 'x64']);
      final c = await run(
          manifestBytes(installers: {'x64': inst(ok), 'arm64': inst(ok)}),
          cfg: cfg);
      expect(c!.architecture, 'arm64');
    });

    test('sem instalador para a arquitetura é recusado', () async {
      expect(run(manifestBytes(installers: {'arm64': inst(ok)})),
          rejected(RejectionReason.noInstallerForArchitecture));
    });

    for (final bad in [
      'http://github.com/dono/dist/releases/download/v1/A.exe',
      'https://github.com/dono/outro/releases/download/v1/A.exe',
      'https://github.com/dono/dist-falso/releases/download/v1/A.exe',
      'https://github.com/dono/dist/releases/download/../../../x/A.exe',
      'https://github.com/dono/dist/releases/download/%2e%2e/A.exe',
      'https://github.com/dono/dist/releases/download/v1/A.exe?x=1',
      'https://evil@github.com/dono/dist/releases/download/v1/A.exe',
      'https://evil.com/dono/dist/releases/download/v1/A.exe',
    ]) {
      test('URL recusada: $bad', () async {
        expect(run(manifestBytes(installers: {'x64': inst(bad)})),
            rejected(RejectionReason.urlNotAllowed));
      });
    }
  });

  test('config exige prefixo terminando em / e alguma chave', () {
    expect(
        () => testConfig(
            publicKey: 'x', prefixes: ['https://github.com/dono/dist']),
        throwsArgumentError);
    expect(
        () => testConfig(publicKey: '', publicKeys: []), throwsArgumentError);
  });
}
