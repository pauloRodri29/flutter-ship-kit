import 'dart:convert';

import 'package:pub_semver/pub_semver.dart';
import 'package:ship/ship.dart';
import 'package:test/test.dart';

void main() {
  final version = Version.parse('1.0.1');
  final validNotes = <String, dynamic>{
    'urgency': 'normal',
    'min_supported_version': null,
    'notes': ['Correção no tempo das tarefas'],
    'warnings': [
      {'level': 'check', 'text': 'Confirmo que não há tarefa em andamento'},
    ],
  };
  final installer = {
    'url': 'https://github.com/o/app-dist/releases/download/v1.0.1/s.exe',
    'size': 100,
    'sha256': 'a' * 64,
  };

  group('validateNotes', () {
    test('notas válidas', () {
      expect(validateNotes(validNotes, version), isEmpty);
    });

    test('rejeita urgência, notas vazias, aviso e campo desconhecido', () {
      final errors = validateNotes({
        'urgency': 'agora',
        'notes': [],
        'warnings': [
          {'level': 'grave', 'text': 'x'},
        ],
        'urgent': true,
      }, version);
      expect(errors, hasLength(4));
    });

    test('min_supported_version não pode passar da versão', () {
      final errors = validateNotes(
          {...validNotes, 'min_supported_version': '1.2.0'}, version);
      expect(errors.single, contains('maior que a versão'));
    });

    test('auto_open é opcional e precisa ser booleano', () {
      expect(
          validateNotes({...validNotes, 'auto_open': true}, version), isEmpty);
      expect(validateNotes({...validNotes, 'auto_open': 'sim'}, version).single,
          contains('auto_open'));
    });

    test('platforms é opcional: sem o campo, todas', () {
      expect(notesPlatforms(validNotes), ['windows', 'android']);
      for (final ok in [
        ['windows'],
        ['android'],
        ['android', 'windows'],
      ]) {
        final notes = {...validNotes, 'platforms': ok};
        expect(validateNotes(notes, version), isEmpty, reason: '$ok');
        expect(notesPlatforms(notes), ok);
      }
      for (final bad in [
        [],
        ['ios'],
        ['windows', 'windows'],
        'windows',
      ]) {
        expect(validateNotes({...validNotes, 'platforms': bad}, version).single,
            contains('"platforms"'),
            reason: '$bad');
      }
    });
  });

  test(
      'platformsLeftOutWarning: avisa só da plataforma habilitada que ficou de fora',
      () {
    final both = enabledPlatforms(android: true);
    final onlyWindows = enabledPlatforms(android: false);
    expect(onlyWindows, ['windows']);
    expect(
        platformsLeftOutWarning({
          'platforms': ['windows']
        }, both),
        contains('não sai para android'));
    expect(
        platformsLeftOutWarning({
          'platforms': ['windows']
        }, onlyWindows),
        isNull);
    expect(platformsLeftOutWarning(<String, dynamic>{}, both), isNull);
    expect(
        platformsLeftOutWarning({
          'platforms': ['windows', 'android']
        }, both),
        isNull);
  });

  group('notesFromModel (prepare)', () {
    const model = '{\n  "urgency": "normal",\n  "auto_open": false,\n'
        '  "notes": [\n    "x"\n  ],\n  "warnings": []\n}\n';

    test('duas plataformas: "platforms" preenchido logo depois do urgency', () {
      final out = notesFromModel(model, releasePlatforms);
      final m = jsonDecode(out) as Map<String, dynamic>;
      expect(m.keys.toList(),
          ['urgency', 'platforms', 'auto_open', 'notes', 'warnings']);
      expect(m['platforms'], ['windows', 'android']);
      // Notas válidas para a mesma versão, e sai para as duas.
      expect(validateNotes(m, Version.parse('1.0.0')), isEmpty);
      expect(notesPlatforms(m), releasePlatforms);
    });

    test('só Windows: "platforms" com uma, para ver para onde sai', () {
      final m = jsonDecode(notesFromModel(model, const ['windows'])) as Map;
      expect(m['platforms'], ['windows']);
      expect(validateNotes(m.cast(), Version.parse('1.0.0')), isEmpty);
    });

    test('campo já no modelo ou JSON inválido: sem mudança', () {
      const own = '{"urgency": "normal", "platforms": ["windows"], '
          '"notes": ["x"]}';
      expect(notesFromModel(own, releasePlatforms), own);
      expect(notesFromModel('{ quebrado', releasePlatforms), '{ quebrado');
    });

    test('mantém o fim de linha do modelo (CRLF)', () {
      final out =
          notesFromModel(model.replaceAll('\n', '\r\n'), releasePlatforms);
      expect(out, contains('\r\n'));
      expect(out.replaceAll('\r\n', ''), isNot(contains('\n')));
    });
  });

  group('buildManifest', () {
    test('monta o schema esperado pelo app', () {
      final m = buildManifest(
        appId: 'com.example.app',
        channel: 'stable',
        version: version,
        build: 9,
        notes: validNotes,
        installers: {'x64': installer},
        publishedAt: DateTime.utc(2026, 12, 8),
      );
      expect(m['schema'], 1);
      expect(m['version'], '1.0.1');
      expect(m['build'], 9);
      expect(m['urgency'], 'normal');
      expect(m['auto_open'], isFalse);
      expect(m['installers'], {'x64': installer});
      expect(m['published_at'], '2026-12-08T00:00:00.000Z');
    });

    test('rejeita url sem https e sha256 inválido', () {
      expect(
        () => buildManifest(
          appId: 'a',
          channel: 'stable',
          version: version,
          build: 1,
          notes: validNotes,
          installers: {
            'x64': {...installer, 'url': 'http://x'},
          },
        ),
        throwsA(isA<ReleaseException>()),
      );
      expect(
        () => buildManifest(
          appId: 'a',
          channel: 'stable',
          version: version,
          build: 1,
          notes: validNotes,
          installers: {
            'x64': {...installer, 'sha256': 'abc'},
          },
        ),
        throwsA(isA<ReleaseException>()),
      );
    });

    test('http só local e só com allowLoopbackHttp (ensaio)', () {
      Map<String, dynamic> build(String url, {bool allow = false}) =>
          buildManifest(
            appId: 'a',
            channel: 'stable',
            version: version,
            build: 1,
            notes: validNotes,
            installers: {
              'x64': {...installer, 'url': url},
            },
            allowLoopbackHttp: allow,
          );
      const local = 'http://127.0.0.1:8787/download/v1.0.1/s.exe';
      expect(() => build(local), throwsA(isA<ReleaseException>()));
      expect(build(local, allow: true)['installers']['x64']['url'], local);
      expect(build('http://localhost/download/s.exe', allow: true), isNotEmpty);
      expect(() => build('http://10.0.0.2/s.exe', allow: true),
          throwsA(isA<ReleaseException>()));
    });
  });

  group('histórico', () {
    Map<String, dynamic> notesOf(String urgency) => {
          'urgency': urgency,
          'notes': ['nota'],
        };

    test('anteriores à versão, da mais nova para a mais antiga, até o limite',
        () {
      final h = buildHistory(
        version: Version.parse('1.3.0'),
        notes: {
          for (final v in ['1.0.0', '1.1.0', '1.2.0', '1.3.0', '1.4.0'])
            Version.parse(v): notesOf('normal'),
        },
        limit: 2,
      );
      expect(h.entries.map((e) => e['version']), ['1.2.0', '1.1.0']);
      expect(h.entries.first, {
        'version': '1.2.0',
        'urgency': 'normal',
        'notes': ['nota'],
        'warnings': []
      });
      expect(h.warnings, isEmpty);
    });

    test('só versões lançadas (tag) e inválidas ficam de fora com aviso', () {
      final h = buildHistory(
        version: Version.parse('1.3.0'),
        notes: {
          Version.parse('1.2.0'): notesOf('normal'),
          Version.parse('1.1.5'): notesOf('normal'), // sem tag
          Version.parse('1.1.0'): notesOf('altíssima'),
          Version.parse('1.0.5'): null, // JSON ilegível
          Version.parse('1.0.0'): notesOf('critical'),
        },
        published: {
          for (final v in ['1.2.0', '1.1.0', '1.0.5', '1.0.0'])
            Version.parse(v),
        },
      );
      expect(h.entries.map((e) => e['version']), ['1.2.0', '1.0.0']);
      expect(h.warnings, hasLength(2));
      expect(h.warnings.first, startsWith('release-notes/1.1.0.json'));
      expect(h.warnings.last, contains('JSON ilegível'));
    });

    test('por plataforma: só as versões publicadas para ela', () {
      Map<Version, Object?> notes() => {
            Version.parse('1.2.0'): {
              ...notesOf('normal'),
              'platforms': ['windows'],
            },
            Version.parse('1.1.0'): {
              ...notesOf('critical'),
              'platforms': ['android'],
            },
            Version.parse('1.0.0'): notesOf('urgent'), // as duas
          };
      List<Object?> versions(String? platform) => buildHistory(
              version: Version.parse('1.3.0'),
              notes: notes(),
              platform: platform)
          .entries
          .map((e) => e['version'])
          .toList();
      expect(versions('windows'), ['1.2.0', '1.0.0']);
      expect(versions('android'), ['1.1.0', '1.0.0']);
      expect(versions(null), ['1.2.0', '1.1.0', '1.0.0']);
    });

    test('limite 0 desliga', () {
      expect(
          buildHistory(
                  version: Version.parse('2.0.0'),
                  notes: {Version.parse('1.0.0'): notesOf('normal')},
                  limit: 0)
              .entries,
          isEmpty);
    });

    test('manifesto: campo só com histórico e corte das mais antigas', () {
      Map<String, dynamic> build(List<Map<String, dynamic>> history,
              [void Function(String)? onWarning]) =>
          buildManifest(
            appId: 'a',
            channel: 'stable',
            version: version,
            build: 1,
            notes: validNotes,
            installers: {'x64': installer},
            history: history,
            onWarning: onWarning,
          );
      expect(build(const []), isNot(contains('history')));

      final big = [
        for (var i = 0; i < 4; i++)
          {
            'version': '1.0.0-$i',
            'urgency': 'normal',
            'notes': ['x' * (70 * 1024)],
            'warnings': [],
          },
      ];
      final warnings = <String>[];
      final m = build(big, warnings.add);
      expect((m['history'] as List).map((e) => e['version']),
          ['1.0.0-0', '1.0.0-1']);
      expect(encodeManifest(m).length, lessThan(historyMaxManifestBytes));
      expect(warnings.single, contains('cortado em 2'));
    });
  });

  group('privateKeyFromFile', () {
    test('só a chave, ou o .txt do keygen', () {
      expect(privateKeyFromFile('  abc=\n'), 'abc=');
      expect(
          privateKeyFromFile('Chave...\n\nPÚBLICA (...):\npub=\n\n'
              'PRIVADA (só no secret):\npriv=\n'),
          'priv=');
      expect(privateKeyFromFile('linha 1\nlinha 2\n'), isNull);
    });
  });

  group('assinatura', () {
    test('assina e verifica; qualquer byte alterado invalida', () async {
      final keys = await generateKeyPair();
      final bytes = encodeManifest({'version': '1.0.1'});
      final sig = await sign(bytes, keys.privateKey);

      expect(await verify(bytes, sig, [keys.publicKey]), isTrue);

      final tampered =
          utf8.encode(utf8.decode(bytes).replaceAll('1.0.1', '9.9.9'));
      expect(await verify(tampered, sig, [keys.publicKey]), isFalse);
    });

    test('outra chave não verifica; lista com rotação aceita qualquer uma',
        () async {
      final oldKeys = await generateKeyPair();
      final newKeys = await generateKeyPair();
      final bytes = encodeManifest({'a': 1});
      final sig = await sign(bytes, newKeys.privateKey);

      expect(await verify(bytes, sig, [oldKeys.publicKey]), isFalse);
      expect(await verify(bytes, sig, [oldKeys.publicKey, newKeys.publicKey]),
          isTrue);
    });

    test('assinatura malformada não verifica', () async {
      final keys = await generateKeyPair();
      expect(await verify([1, 2], 'não-é-base64', [keys.publicKey]), isFalse);
      expect(await verify([1, 2], base64.encode([1, 2]), [keys.publicKey]),
          isFalse);
    });

    test('publicKeyOf deriva a pública da privada', () async {
      final keys = await generateKeyPair();
      expect(await publicKeyOf(keys.privateKey), keys.publicKey);
    });
  });
}
