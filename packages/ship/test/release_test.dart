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
